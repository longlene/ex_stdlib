%%% @doc
%%% Test suite for the process module.
%%% @end
-module(process_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

process_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_alive_with_pid/0,
      fun test_alive_with_name/0,
      fun test_alive_with_remote_name/0,
      fun test_alive_dead_process/0,
      fun test_monitor_and_demonitor/0,
      fun test_demonitor_with_options/0,
      fun test_flag/0,
      fun test_info_current_process/0,
      fun test_info_other_process/0,
      fun test_info_dead_process/0,
      fun test_info_with_item/0,
      fun test_sleep/0,
      fun test_exit_process/0,
      fun test_timer_functions/0,
      fun test_group_leader/0,
      fun test_process_dictionary/0,
      fun test_registration/0,
      fun test_resolve_process_internal/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    % Clean up any test processes or registrations
    lists:foreach(fun(Name) ->
        try process:unregister(Name) catch _:_ -> ok end
    end, [test_process, another_test_process]).

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_alive_with_pid() ->
    % Test with current process
    ?assert(process:alive(self())),

    % Test with spawned process
    Pid = spawn(fun() -> timer:sleep(100) end),
    ?assert(process:alive(Pid)),

    % Wait for process to die
    timer:sleep(150),
    ?assertNot(process:alive(Pid)).

test_alive_with_name() ->
    % Register current process
    process:register(test_process, self()),
    ?assert(process:alive(test_process)),

    % Unregister
    process:unregister(test_process),
    ?assertNot(process:alive(test_process)),

    % Test with non-existent name
    ?assertNot(process:alive(non_existent_process)).

test_alive_with_remote_name() ->
    % Test with local node (should work same as local name)
    process:register(test_process, self()),
    ?assert(process:alive({test_process, node()})),
    process:unregister(test_process),

    % Test with non-existent remote process
    ?assertNot(process:alive({non_existent, 'non_existent@localhost'})).

test_alive_dead_process() ->
    % Create a process that dies immediately
    Pid = spawn(fun() -> exit(normal) end),
    timer:sleep(10), % Let it die
    ?assertNot(process:alive(Pid)).

test_monitor_and_demonitor() ->
    Pid = spawn(fun() -> timer:sleep(1000) end),

    % Monitor the process
    MonitorRef = process:monitor(Pid),
    ?assert(is_reference(MonitorRef)),

    % Demonitor
    ?assertEqual(true, process:demonitor(MonitorRef)),

    % Clean up
    process:exit(Pid, kill).

test_demonitor_with_options() ->
    Pid = spawn(fun() -> timer:sleep(1000) end),

    MonitorRef = process:monitor(Pid),
    ?assertEqual(true, process:demonitor(MonitorRef, [info])),

    % Clean up
    process:exit(Pid, kill).

test_flag() ->
    % Test setting trap_exit flag
    OldValue = process:flag(trap_exit, true),
    ?assertEqual(true, process:flag(trap_exit, OldValue)).

test_info_current_process() ->
    Info = process:info(),
    ?assert(is_list(Info)),
    ?assert(length(Info) > 0),

    % Check that some expected keys are present
    Keys = [Key || {Key, _} <- Info],
    ?assert(lists:member(status, Keys)),
    ?assert(lists:member(heap_size, Keys)).

test_info_other_process() ->
    Pid = spawn(fun() -> timer:sleep(1000) end),

    Info = process:info(Pid),
    ?assert(is_list(Info)),
    ?assert(length(Info) > 0),

    % Clean up
    process:exit(Pid, kill).

test_info_dead_process() ->
    Pid = spawn(fun() -> exit(normal) end),
    timer:sleep(10), % Let it die

    ?assertEqual(undefined, process:info(Pid)).

test_info_with_item() ->
    Pid = spawn(fun() -> timer:sleep(1000) end),

    StatusInfo = process:info(Pid, status),
    ?assertMatch({status, _}, StatusInfo),

    % Test with dead process
    process:exit(Pid, kill),
    timer:sleep(10),
    ?assertEqual(undefined, process:info(Pid, status)).

test_sleep() ->
    Start = erlang:system_time(millisecond),
    process:sleep(50),
    End = erlang:system_time(millisecond),

    % Should have slept for at least 50ms
    ?assert(End - Start >= 45). % Allow some margin for timing variations

test_exit_process() ->
    Pid = spawn(fun() -> timer:sleep(1000) end),
    ?assert(process:alive(Pid)),

    ?assertEqual(true, process:exit(Pid, kill)),
    timer:sleep(10),
    ?assertNot(process:alive(Pid)),

    % Test exiting non-existent process
    ?assertEqual(true, process:exit(Pid, kill)).

test_timer_functions() ->
    % Test send_after
    TimerRef1 = process:send_after(50, self(), test_message),
    ?assert(is_reference(TimerRef1)),

    % Test send_interval
    {ok, TimerRef2} = process:send_interval(100, self(), interval_message),
    ?assertMatch({interval, _}, TimerRef2),

    % Wait for first message
    receive
        test_message -> ok
    after 100 ->
        ?assert(false) % Should receive message
    end,

    % Cancel interval timer
    timer:cancel(TimerRef2),

    % Clean up any interval messages
    receive
        interval_message -> ok
    after 150 -> ok
    end.

test_group_leader() ->
    GroupLeader = process:group_leader(),
    ?assert(is_pid(GroupLeader)),

    % Test setting group leader
    Pid = spawn(fun() -> timer:sleep(1000) end),
    ?assertEqual(true, process:group_leader(GroupLeader, Pid)),

    % Clean up
    process:exit(Pid, kill).

test_process_dictionary() ->
    % Clear dictionary first
    process:erase(),

    % Test get empty dictionary
    ?assertEqual([], process:get()),
    ?assertEqual([], process:get_keys()),

    % Test put and get
    ?assertEqual(undefined, process:put(test_key, test_value)),
    ?assertEqual(test_value, process:get(test_key)),
    ?assertEqual([test_key], process:get_keys()),
    ?assertEqual([test_key], process:get_keys(test_value)),

    % Test put another value
    ?assertEqual(undefined, process:put(another_key, another_value)),
    Dict = process:get(),
    ?assertEqual(2, length(Dict)),
    ?assert(lists:member({test_key, test_value}, Dict)),
    ?assert(lists:member({another_key, another_value}, Dict)),

    % Test erase specific key
    ?assertEqual(test_value, process:erase(test_key)),
    ?assertEqual(undefined, process:get(test_key)),
    ?assertEqual([another_key], process:get_keys()),

    % Test erase all
    ?assertEqual([{another_key, another_value}], process:erase()),
    ?assertEqual([], process:get()).

test_registration() ->
    % Test whereis non-existent
    ?assertEqual(undefined, process:whereis(non_existent_process)),

    % Test register current process
    ?assertEqual(true, process:register(test_process, self())),
    ?assertEqual(self(), process:whereis(test_process)),

    % Test registered list
    RegisteredList = process:registered(),
    ?assert(lists:member(test_process, RegisteredList)),

    % Test unregister
    ?assertEqual(true, process:unregister(test_process)),
    ?assertEqual(undefined, process:whereis(test_process)),

    % Test register other process
    Pid = spawn(fun() -> timer:sleep(1000) end),
    ?assertEqual(true, process:register(another_test_process, Pid)),
    ?assertEqual(Pid, process:whereis(another_test_process)),

    % Clean up
    process:unregister(another_test_process),
    process:exit(Pid, kill).

test_resolve_process_internal() ->
    % This tests the internal resolve_process function through public APIs

    % Test with current process PID
    ?assert(process:alive(self())),

    % Test with dead PID
    DeadPid = spawn(fun() -> exit(normal) end),
    timer:sleep(10),
    ?assertNot(process:alive(DeadPid)),

    % Test with registered name
    process:register(test_process, self()),
    ?assert(process:alive(test_process)),
    process:unregister(test_process),

    % Test send_after with invalid process should fail
    ?assertError({badarg, invalid_process},
                 process:send_after(100, invalid_process, test)).