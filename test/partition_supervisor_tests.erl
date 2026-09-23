%%% @doc
%%% Test suite for the partition_supervisor module.
%%% @end
-module(partition_supervisor_tests).

-compile({no_auto_import,[is_process_alive/1]}).

-include_lib("eunit/include/eunit.hrl").

-export([test_worker_start_link/0, test_worker_start_link/2]).

%%%=============================================================================
%%% Test groups
%%%=============================================================================

partition_supervisor_test_() ->
    [
      fun test_start_link/0,
      fun test_partition_distribution/0,
      fun test_start_child/0,
      fun test_terminate_child/0,
      fun test_which_children/0,
      fun test_count_children/0,
      fun test_partitions/0,
      fun test_whereis_name/0,
      fun test_custom_hash_function/0,
      fun test_stop/0
     ].

%% Unlinks and shuts down a linked process, waiting until it is gone.
stop_proc(undefined) ->
    ok;
stop_proc(Pid) ->
    unlink(Pid),
    MRef = monitor(process, Pid),
    exit(Pid, shutdown),
    receive {'DOWN', MRef, process, Pid, _} -> ok end.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    ok.

%%%=============================================================================
%%% Test worker module
%%%=============================================================================

% Simple test worker
% start_child/3 appends its arguments to the child spec's start args
test_worker_start_link() ->
    test_worker_start_link([]).

test_worker_start_link(Arg1, Arg2) ->
    test_worker_start_link([Arg1, Arg2]).

test_worker_start_link(Args) ->
    {ok, spawn_link(fun() -> test_worker_loop(Args) end)}.

test_worker_loop(Args) ->
    receive
        {get_args, From} ->
            From ! {args, Args},
            test_worker_loop(Args);
        stop ->
            ok;
        _ ->
            test_worker_loop(Args)
    end.

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_start_link() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 4,
        child_spec => ChildSpec
    },

    % Test unnamed start
    {ok, Pid} = partition_supervisor:start_link(Options),
    ?assert(is_pid(Pid)),
    ?assert(is_process_alive(Pid)),

    % Test that we have the expected number of partitions
    ?assertEqual(4, partition_supervisor:partitions(Pid)),

    % Test named start
    {ok, NamedPid} = partition_supervisor:start_link(test_partition_sup, Options),
    ?assert(is_pid(NamedPid)),
    ?assertEqual(NamedPid, whereis(test_partition_sup)),

    % Cleanup
    stop_proc(Pid),
    stop_proc(NamedPid).

test_partition_distribution() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 4,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Test that different keys map to different partitions
    Partition0 = partition_supervisor:partition_for(Pid, key_that_hashes_to_0),
    Partition1 = partition_supervisor:partition_for(Pid, key_that_hashes_to_1),

    ?assert(is_integer(Partition0)),
    ?assert(is_integer(Partition1)),
    ?assert(Partition0 >= 0),
    ?assert(Partition0 < 4),
    ?assert(Partition1 >= 0),
    ?assert(Partition1 < 4),

    % Test same key always maps to same partition
    SamePartition = partition_supervisor:partition_for(Pid, key_that_hashes_to_0),
    ?assertEqual(Partition0, SamePartition),

    % Cleanup
    stop_proc(Pid).

test_start_child() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 3,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Start children in different partitions
    {ok, Child1} = partition_supervisor:start_child(Pid, user_123, [arg1, arg2]),
    {ok, Child2} = partition_supervisor:start_child(Pid, user_456, [arg3, arg4]),
    {ok, Child3} = partition_supervisor:start_child(Pid, user_789, [arg5, arg6]),

    ?assert(is_pid(Child1)),
    ?assert(is_pid(Child2)),
    ?assert(is_pid(Child3)),
    ?assert(is_process_alive(Child1)),
    ?assert(is_process_alive(Child2)),
    ?assert(is_process_alive(Child3)),

    % Test that children received correct arguments
    Child1 ! {get_args, self()},
    receive
        {args, Args1} -> ?assertEqual([arg1, arg2], Args1)
    after 1000 -> ?assert(false)
    end,

    Child2 ! {get_args, self()},
    receive
        {args, Args2} -> ?assertEqual([arg3, arg4], Args2)
    after 1000 -> ?assert(false)
    end,

    % Cleanup
    Child1 ! stop,
    Child2 ! stop,
    Child3 ! stop,
    stop_proc(Pid).

test_terminate_child() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 2,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Start a child
    {ok, Child} = partition_supervisor:start_child(Pid, test_key, []),
    ?assert(is_process_alive(Child)),

    % Terminate the child
    ok = partition_supervisor:terminate_child(Pid, Child),
    timer:sleep(10), % Give it time to terminate
    ?assertNot(is_process_alive(Child)),

    % Test terminating non-existent child
    ?assertEqual({error, not_found}, partition_supervisor:terminate_child(Pid, self())),

    % Cleanup
    stop_proc(Pid).

test_which_children() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 2,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Initially no children
    ?assertEqual([], partition_supervisor:which_children(Pid)),
    ?assertEqual([], partition_supervisor:which_children(Pid, 0)),
    ?assertEqual([], partition_supervisor:which_children(Pid, 1)),

    % Start children
    {ok, Child1} = partition_supervisor:start_child(Pid, key1, []),
    {ok, Child2} = partition_supervisor:start_child(Pid, key2, []),

    % Check children count
    AllChildren = partition_supervisor:which_children(Pid),
    ?assertEqual(2, length(AllChildren)),

    % Verify children are in the list
    ChildPids = [ChildPid || {_, ChildPid, _, _} <- AllChildren],
    ?assert(lists:member(Child1, ChildPids)),
    ?assert(lists:member(Child2, ChildPids)),

    % Cleanup
    Child1 ! stop,
    Child2 ! stop,
    stop_proc(Pid).

test_count_children() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 2,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Initially no active children
    InitialCounts = partition_supervisor:count_children(Pid),
    ?assertEqual(0, proplists:get_value(active, InitialCounts)),
    ?assertEqual(0, proplists:get_value(workers, InitialCounts)),

    % Start children
    {ok, Child1} = partition_supervisor:start_child(Pid, key1, []),
    {ok, Child2} = partition_supervisor:start_child(Pid, key2, []),

    % Check updated counts
    UpdatedCounts = partition_supervisor:count_children(Pid),
    ?assertEqual(2, proplists:get_value(active, UpdatedCounts)),
    ?assertEqual(2, proplists:get_value(workers, UpdatedCounts)),

    % Cleanup
    Child1 ! stop,
    Child2 ! stop,
    stop_proc(Pid).

test_partitions() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    % Test different partition counts
    Options3 = #{partitions => 3, child_spec => ChildSpec},
    {ok, Pid3} = partition_supervisor:start_link(Options3),
    ?assertEqual(3, partition_supervisor:partitions(Pid3)),

    Options8 = #{partitions => 8, child_spec => ChildSpec},
    {ok, Pid8} = partition_supervisor:start_link(Options8),
    ?assertEqual(8, partition_supervisor:partitions(Pid8)),

    % Cleanup
    stop_proc(Pid3),
    stop_proc(Pid8).

test_whereis_name() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    Options = #{
        partitions => 2,
        child_spec => ChildSpec
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % Test whereis_name returns partition supervisor PID
    PartitionPid = partition_supervisor:whereis_name(Pid, test_key),
    ?assert(is_pid(PartitionPid)),

    % Same key should always return same partition
    SamePartitionPid = partition_supervisor:whereis_name(Pid, test_key),
    ?assertEqual(PartitionPid, SamePartitionPid),

    % Cleanup
    stop_proc(Pid).

test_custom_hash_function() ->
    ChildSpec = #{
        id => test_worker,
        start => {?MODULE, test_worker_start_link, []},
        restart => temporary,
        shutdown => 5000,
        type => worker
    },

    % Custom hash function that always returns 0
    CustomHash = fun(_Key) -> 0 end,

    Options = #{
        partitions => 4,
        child_spec => ChildSpec,
        hash_function => CustomHash
    },

    {ok, Pid} = partition_supervisor:start_link(Options),

    % All keys should map to partition 0
    ?assertEqual(0, partition_supervisor:partition_for(Pid, any_key)),
    ?assertEqual(0, partition_supervisor:partition_for(Pid, another_key)),
    ?assertEqual(0, partition_supervisor:partition_for(Pid, 12345)),

    % Cleanup
    stop_proc(Pid).

test_stop() ->
    ChildSpec = #{id => test_worker, start => {?MODULE, test_worker_start_link, []}},
    {ok, Pid} = partition_supervisor:start_link(stop_test_sup, #{partitions => 2, child_spec => ChildSpec}),
    unlink(Pid),
    ?assertEqual(ok, partition_supervisor:stop(stop_test_sup)),
    ?assertNot(is_process_alive(Pid)),
    {ok, Pid2} = partition_supervisor:start_link(#{partitions => 2, child_spec => ChildSpec}),
    ?assertEqual(ok, partition_supervisor:stop(Pid2, normal, 1000)),
    ?assertNot(is_process_alive(Pid2)).

%%%=============================================================================
%%% Helper functions
%%%=============================================================================

% Helper to check if process is alive
is_process_alive(Pid) ->
    case is_pid(Pid) of
        true -> erlang:is_process_alive(Pid);
        false -> false
    end.