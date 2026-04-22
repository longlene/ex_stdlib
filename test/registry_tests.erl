%%% @doc
%%% Test suite for the registry module.
%%% @end
-module(registry_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

registry_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_unique_registry_start/0,
      fun test_duplicate_registry_start/0,
      fun test_unique_register_success/0,
      fun test_unique_register_conflict/0,
      fun test_duplicate_register_multiple/0,
      fun test_unregister/0,
      fun test_lookup_empty/0,
      fun test_lookup_unique/0,
      fun test_lookup_duplicate/0,
      fun test_keys/0,
      fun test_values_unique/0,
      fun test_values_duplicate/0,
      fun test_update_value_unique/0,
      fun test_update_value_duplicate/0,
      fun test_process_death_cleanup/0,
      fun test_dispatch_empty/0,
      fun test_dispatch_with_entries/0,
      fun test_via_interface/0,
      fun test_concurrent_registration/0,
      fun test_pubsub_pattern/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    % Clean up any remaining registries
    lists:foreach(fun(Name) ->
        case whereis(Name) of
            undefined -> ok;
            Pid -> exit(Pid, shutdown)
        end
    end, [unique_test_registry, duplicate_test_registry, test_registry]).

%%%=============================================================================
%%% Basic functionality tests
%%%=============================================================================

test_unique_registry_start() ->
    {ok, Pid} = registry:start_link([{keys, unique}, {name, unique_test_registry}]),
    ?assert(is_pid(Pid)),
    ?assertEqual(Pid, whereis(unique_test_registry)),
    exit(Pid, shutdown).

test_duplicate_registry_start() ->
    {ok, Pid} = registry:start_link([{keys, duplicate}, {name, duplicate_test_registry}]),
    ?assert(is_pid(Pid)),
    ?assertEqual(Pid, whereis(duplicate_test_registry)),
    exit(Pid, shutdown).

test_unique_register_success() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    {ok, RegPid} = registry:register(test_registry, "key1", "value1"),
    ?assert(is_pid(RegPid)),

    Result = registry:lookup(test_registry, "key1"),
    ?assertEqual([{self(), "value1"}], Result),

    exit(whereis(test_registry), shutdown).

test_unique_register_conflict() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    % First registration succeeds
    {ok, _} = registry:register(test_registry, "key1", "value1"),

    % Second registration from another process should fail
    Parent = self(),
    spawn(fun() ->
        Result = registry:register(test_registry, "key1", "value2"),
        Parent ! {register_result, Result}
    end),

    receive
        {register_result, {error, {already_registered, Pid}}} ->
            ?assertEqual(self(), Pid)
    after 1000 ->
        ?assert(false) % Should not timeout
    end,

    exit(whereis(test_registry), shutdown).

test_duplicate_register_multiple() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    % Register same key multiple times from same process
    {ok, _} = registry:register(test_registry, "key1", "value1"),
    {ok, _} = registry:register(test_registry, "key1", "value2"),

    Result = registry:lookup(test_registry, "key1"),
    ?assertEqual(2, length(Result)),
    ?assert(lists:member({self(), "value1"}, Result)),
    ?assert(lists:member({self(), "value2"}, Result)),

    exit(whereis(test_registry), shutdown).

test_unregister() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", "value1"),
    ?assertEqual([{self(), "value1"}], registry:lookup(test_registry, "key1")),

    ok = registry:unregister(test_registry, "key1"),
    ?assertEqual([], registry:lookup(test_registry, "key1")),

    exit(whereis(test_registry), shutdown).

test_lookup_empty() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    Result = registry:lookup(test_registry, "nonexistent"),
    ?assertEqual([], Result),

    exit(whereis(test_registry), shutdown).

test_lookup_unique() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", "value1"),
    Result = registry:lookup(test_registry, "key1"),
    ?assertEqual([{self(), "value1"}], Result),

    exit(whereis(test_registry), shutdown).

test_lookup_duplicate() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    Parent = self(),
    Pid1 = spawn(fun() ->
        registry:register(test_registry, "key1", "value1"),
        Parent ! {registered, self()},
        timer:sleep(100)
    end),

    Pid2 = spawn(fun() ->
        registry:register(test_registry, "key1", "value2"),
        Parent ! {registered, self()},
        timer:sleep(100)
    end),

    receive {registered, Pid1} -> ok end,
    receive {registered, Pid2} -> ok end,

    Result = registry:lookup(test_registry, "key1"),
    ?assertEqual(2, length(Result)),
    ?assert(lists:member({Pid1, "value1"}, Result)),
    ?assert(lists:member({Pid2, "value2"}, Result)),

    exit(whereis(test_registry), shutdown).

test_keys() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", "value1"),
    {ok, _} = registry:register(test_registry, "key2", "value2"),
    {ok, _} = registry:register(test_registry, "key1", "value3"), % duplicate key

    Keys = registry:keys(test_registry, self()),
    ?assertEqual(3, length(Keys)), % Should have 3 entries (including duplicate)
    ?assert(lists:member("key1", Keys)),
    ?assert(lists:member("key2", Keys)),

    exit(whereis(test_registry), shutdown).

test_values_unique() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", "value1"),

    Values = registry:values(test_registry, "key1", self()),
    ?assertEqual(["value1"], Values),

    % Test with different process
    Values2 = registry:values(test_registry, "key1", spawn(fun() -> ok end)),
    ?assertEqual([], Values2),

    exit(whereis(test_registry), shutdown).

test_values_duplicate() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", "value1"),
    {ok, _} = registry:register(test_registry, "key1", "value2"),

    Values = registry:values(test_registry, "key1", self()),
    ?assertEqual(2, length(Values)),
    ?assert(lists:member("value1", Values)),
    ?assert(lists:member("value2", Values)),

    exit(whereis(test_registry), shutdown).

test_update_value_unique() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", 10),

    {15, 10} = registry:update_value(test_registry, "key1", fun(X) -> X + 5 end),

    Result = registry:lookup(test_registry, "key1"),
    ?assertEqual([{self(), 15}], Result),

    exit(whereis(test_registry), shutdown).

test_update_value_duplicate() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "key1", 10),

    Result = registry:update_value(test_registry, "key1", fun(X) -> X + 5 end),
    ?assertMatch({error, _}, Result),

    exit(whereis(test_registry), shutdown).

test_process_death_cleanup() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    Parent = self(),
    Pid = spawn(fun() ->
        registry:register(test_registry, "key1", "value1"),
        Parent ! {registered, self()},
        timer:sleep(50) % Short sleep then exit
    end),

    receive {registered, Pid} -> ok end,

    % Verify registration exists
    Result1 = registry:lookup(test_registry, "key1"),
    ?assertEqual([{Pid, "value1"}], Result1),

    % Wait for process to die
    timer:sleep(100),

    % Verify registration is cleaned up
    Result2 = registry:lookup(test_registry, "key1"),
    ?assertEqual([], Result2),

    exit(whereis(test_registry), shutdown).

test_dispatch_empty() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    Parent = self(),
    registry:dispatch(test_registry, "nonexistent", fun(_Entries) ->
        Parent ! callback_called
    end),

    % Should not receive callback_called message
    receive
        callback_called -> ?assert(false)
    after 100 -> ok
    end,

    exit(whereis(test_registry), shutdown).

test_dispatch_with_entries() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    {ok, _} = registry:register(test_registry, "hello", {io, format}),

    Parent = self(),
    registry:dispatch(test_registry, "hello", fun(Entries) ->
        Parent ! {dispatch_called, Entries}
    end),

    receive
        {dispatch_called, Entries} ->
            ?assertEqual([{self(), {io, format}}], Entries)
    after 1000 ->
        ?assert(false) % Should not timeout
    end,

    exit(whereis(test_registry), shutdown).

test_via_interface() ->
    {ok, _} = registry:start_link([{keys, unique}, {name, test_registry}]),

    % Test via_register
    yes = registry:via_register(test_registry, {"agent", "metadata"}, self()),

    % Test via_whereis
    ?assertEqual(self(), registry:via_whereis(test_registry, {"agent", "metadata"})),
    ?assertEqual(self(), registry:via_whereis(test_registry, "agent")),

    % Test via_send
    self() ! clear_mailbox,
    receive clear_mailbox -> ok end,

    registry:via_send(test_registry, "agent", test_message, []),
    receive
        test_message -> ok
    after 1000 ->
        ?assert(false) % Should receive message
    end,

    % Test via_unregister
    ok = registry:via_unregister(test_registry, "agent", self()),
    ?assertEqual(undefined, registry:via_whereis(test_registry, "agent")),

    exit(whereis(test_registry), shutdown).

test_concurrent_registration() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    Parent = self(),
    NumProcs = 50,

    % Spawn multiple processes that register concurrently
    Pids = [spawn(fun() ->
        Key = "concurrent_key",
        Value = N,
        registry:register(test_registry, Key, Value),
        Parent ! {registered, self(), Value}
    end) || N <- lists:seq(1, NumProcs)],

    % Wait for all registrations
    [receive {registered, Pid, _} -> ok end || Pid <- Pids],

    % Check that all registrations succeeded
    Entries = registry:lookup(test_registry, "concurrent_key"),
    ?assertEqual(NumProcs, length(Entries)),

    exit(whereis(test_registry), shutdown).

test_pubsub_pattern() ->
    {ok, _} = registry:start_link([{keys, duplicate}, {name, test_registry}]),

    % Simulate multiple subscribers
    Parent = self(),
    _Subscriber1 = spawn(fun() ->
        registry:register(test_registry, "news", subscriber1),
        receive
            {broadcast, Msg} -> Parent ! {received, subscriber1, Msg}
        end
    end),

    _Subscriber2 = spawn(fun() ->
        registry:register(test_registry, "news", subscriber2),
        receive
            {broadcast, Msg} -> Parent ! {received, subscriber2, Msg}
        end
    end),

    timer:sleep(10), % Let registrations complete

    % Broadcast a message to all subscribers
    Message = "Breaking News!",
    registry:dispatch(test_registry, "news", fun(Entries) ->
        [Pid ! {broadcast, Message} || {Pid, _Value} <- Entries]
    end),

    % Verify both subscribers received the message
    receive {received, subscriber1, Message} -> ok after 1000 -> ?assert(false) end,
    receive {received, subscriber2, Message} -> ok after 1000 -> ?assert(false) end,

    exit(whereis(test_registry), shutdown).