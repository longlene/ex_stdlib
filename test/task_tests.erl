%%% @doc
%%% Test suite for the task module.
%%% @end
-module(task_tests).

-include_lib("eunit/include/eunit.hrl").

% Include task record definition
-record(task, {
    pid :: pid() | undefined,
    ref :: reference(),
    owner :: pid(),
    mfa :: mfa()
}).

%%%=============================================================================
%%% Test groups
%%%=============================================================================

task_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_async_with_fun/0,
      fun test_async_with_mfa/0,
      fun test_await_success/0,
      fun test_await_timeout/0,
      fun test_await_error/0,
      fun test_await_exit/0,
      fun test_await_throw/0,
      fun test_await_not_owner/0,
      fun test_yield_success/0,
      fun test_yield_timeout/0,
      fun test_yield_error/0,
      fun test_yield_not_owner/0,
      fun test_start_link_with_fun/0,
      fun test_start_link_with_mfa/0,
      fun test_start_with_fun/0,
      fun test_start_with_mfa/0,
      fun test_shutdown_completed_task/0,
      fun test_shutdown_running_task/0,
      fun test_shutdown_timeout/0,
      fun test_shutdown_not_owner/0,
      fun test_completed/0,
      fun test_concurrent_tasks/0,
      fun test_linked_behavior/0,
      fun test_tuple_result_not_mistaken_for_error/0,
      fun test_await_down/0,
      fun test_await_many/0,
      fun test_await_many_error/0,
      fun test_await_many_timeout/0,
      fun test_yield_many/0,
      fun test_yield_many_limit/0,
      fun test_yield_many_kill_task/0,
      fun test_ignore/0,
      fun test_shutdown_brutal_kill/0,
      fun test_late_reply_dropped/0,
      fun test_child_spec/0,
      fun test_async_stream/0,
      fun test_async_stream_mfa/0,
      fun test_async_stream_unordered/0,
      fun test_async_stream_errors/0,
      fun test_async_stream_max_concurrency/0,
      fun test_async_stream_kill_task/0,
      fun test_async_stream_timeout_exit/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    ok.

%%%=============================================================================
%%% Basic async/await tests
%%%=============================================================================

test_async_with_fun() ->
    Task = task:async(fun() -> 42 end),
    ?assertMatch(#task{}, Task),
    #task{pid = Pid, ref = Ref, owner = Owner} = Task,
    ?assert(is_pid(Pid)),
    ?assert(is_reference(Ref)),
    ?assertEqual(self(), Owner).

test_async_with_mfa() ->
    Task = task:async(erlang, '+', [1, 2]),
    ?assertMatch(#task{mfa = {erlang, '+', 2}}, Task),
    #task{pid = Pid, ref = Ref, owner = Owner} = Task,
    ?assert(is_pid(Pid)),
    ?assert(is_reference(Ref)),
    ?assertEqual(self(), Owner).

test_await_success() ->
    Task = task:async(fun() -> 42 end),
    ?assertEqual(42, task:await(Task)).

test_await_timeout() ->
    Task = task:async(fun() ->
        timer:sleep(100),
        42
    end),
    ?assertExit({timeout, _}, task:await(Task, 50)).

test_await_error() ->
    Task = task:async(fun() -> error(test_error) end),
    ?assertError(test_error, task:await(Task)).

test_await_exit() ->
    Task = task:async(fun() -> exit(test_exit) end),
    ?assertExit(test_exit, task:await(Task)).

test_await_throw() ->
    Task = task:async(fun() -> throw(test_throw) end),
    ?assertThrow(test_throw, task:await(Task)).

test_await_not_owner() ->
    Task = task:async(fun() -> 42 end),
    _Pid = spawn(fun() ->
        ?assertError({not_owner, _}, task:await(Task))
    end),
    % Wait for the spawned process to complete
    timer:sleep(10),
    % Clean up our task
    task:await(Task).

%%%=============================================================================
%%% Yield tests
%%%=============================================================================

test_yield_success() ->
    Task = task:async(fun() -> 42 end),
    ?assertEqual({ok, 42}, task:yield(Task)).

test_yield_timeout() ->
    Task = task:async(fun() ->
        timer:sleep(100),
        42
    end),
    ?assertEqual(nil, task:yield(Task, 50)),
    % Clean up
    task:shutdown(Task).

test_yield_error() ->
    Task = task:async(fun() -> error(test_error) end),
    ?assertEqual({exit, test_error}, task:yield(Task)).

test_yield_not_owner() ->
    Task = task:async(fun() -> 42 end),
    _Pid = spawn(fun() ->
        ?assertError({not_owner, _}, task:yield(Task))
    end),
    % Wait for the spawned process to complete
    timer:sleep(10),
    % Clean up our task
    task:await(Task).

%%%=============================================================================
%%% Start/start_link tests
%%%=============================================================================

test_start_link_with_fun() ->
    Parent = self(),
    {ok, Pid} = task:start_link(fun() ->
        Parent ! {completed, self()},
        ok
    end),
    ?assert(is_pid(Pid)),
    receive
        {completed, Pid} -> ok
    after 1000 ->
        ?assert(false) % Should not timeout
    end.

test_start_link_with_mfa() ->
    Parent = self(),
    {ok, Pid} = task:start_link(erlang, send, [Parent, completed]),
    ?assert(is_pid(Pid)),
    receive
        completed -> ok
    after 1000 ->
        ?assert(false) % Should not timeout
    end.

test_start_with_fun() ->
    Parent = self(),
    {ok, Pid} = task:start(fun() ->
        Parent ! {completed, self()},
        ok
    end),
    ?assert(is_pid(Pid)),
    receive
        {completed, Pid} -> ok
    after 1000 ->
        ?assert(false) % Should not timeout
    end.

test_start_with_mfa() ->
    Parent = self(),
    {ok, Pid} = task:start(erlang, send, [Parent, completed]),
    ?assert(is_pid(Pid)),
    receive
        completed -> ok
    after 1000 ->
        ?assert(false) % Should not timeout
    end.

%%%=============================================================================
%%% Shutdown tests
%%%=============================================================================

test_shutdown_completed_task() ->
    Task = task:async(fun() -> 42 end),
    % Let the task complete
    timer:sleep(10),
    ?assertEqual({ok, 42}, task:shutdown(Task)).

test_shutdown_running_task() ->
    Task = task:async(fun() ->
        timer:sleep(1000),
        42
    end),
    ?assertEqual(nil, task:shutdown(Task, 100)).

test_shutdown_timeout() ->
    % Create a task that ignores exit signals
    Task = task:async(fun() ->
        process_flag(trap_exit, true),
        receive
            {'EXIT', _, shutdown} ->
                timer:sleep(2000),  % Ignore shutdown and sleep longer than timeout
                42
        end
    end),
    ?assertEqual(nil, task:shutdown(Task, 100)).

test_shutdown_not_owner() ->
    Task = task:async(fun() ->
        timer:sleep(100),
        42
    end),
    _Pid = spawn(fun() ->
        ?assertError({not_owner, _}, task:shutdown(Task))
    end),
    % Wait for the spawned process to complete
    timer:sleep(10),
    % Clean up our task
    task:shutdown(Task).

%%%=============================================================================
%%% Completed task tests
%%%=============================================================================

test_completed() ->
    ?assertEqual(42, task:await(task:completed(42))),
    ?assertEqual({ok, 42}, task:yield(task:completed(42))),
    ?assertEqual({ok, 42}, task:shutdown(task:completed(42))).

%%%=============================================================================
%%% Advanced tests
%%%=============================================================================

test_concurrent_tasks() ->
    NumTasks = 10,
    Tasks = [task:async(fun() -> N * 2 end) || N <- lists:seq(1, NumTasks)],
    Results = [task:await(Task) || Task <- Tasks],
    Expected = [N * 2 || N <- lists:seq(1, NumTasks)],
    ?assertEqual(Expected, Results).

test_linked_behavior() ->
    process_flag(trap_exit, true),

    % Test that task is linked to parent
    Task = task:async(fun() ->
        timer:sleep(100),
        42
    end),

    % Kill the task process
    exit(Task#task.pid, kill),

    % We should receive an EXIT signal
    receive
        {'EXIT', Pid, killed} when Pid =:= Task#task.pid ->
            ok
    after 1000 ->
        ?assert(false) % Should have received EXIT signal
    end,

    process_flag(trap_exit, false).

test_tuple_result_not_mistaken_for_error() ->
    Task = task:async(fun() -> {error, reason, stack} end),
    ?assertEqual({error, reason, stack}, task:await(Task)).

test_await_down() ->
    process_flag(trap_exit, true),
    Task = task:async(fun() -> timer:sleep(infinity) end),
    exit(Task#task.pid, boom),
    ?assertExit({boom, {task, await, _}}, task:await(Task)),
    receive {'EXIT', _, boom} -> ok after 1000 -> ?assert(false) end,
    process_flag(trap_exit, false).

%%%=============================================================================
%%% Multiple tasks
%%%=============================================================================

test_await_many() ->
    Tasks = [task:async(fun() -> timer:sleep(30 - N * 10), N end) || N <- [1, 2, 3]],
    ?assertEqual([1, 2, 3], task:await_many(Tasks)),
    ?assertEqual([], task:await_many([])).

test_await_many_error() ->
    Slow = task:async(fun() -> timer:sleep(50), ok end),
    Bad = task:async(fun() -> error(boom) end),
    ?assertError(boom, task:await_many([Slow, Bad])),
    task:shutdown(Slow).

test_await_many_timeout() ->
    Tasks = [task:async(fun() -> timer:sleep(200) end)],
    ?assertExit({timeout, {task, await_many, _}}, task:await_many(Tasks, 20)),
    [task:shutdown(T) || T <- Tasks].

test_yield_many() ->
    T1 = task:async(fun() -> one end),
    T2 = task:async(fun() -> error(bad) end),
    T3 = task:async(fun() -> timer:sleep(200), three end),
    ?assertEqual([{T1, {ok, one}}, {T2, {exit, bad}}, {T3, nil}],
                 task:yield_many([T1, T2, T3], 50)),
    ?assertEqual({ok, three}, task:yield(T3, 1000)).

test_yield_many_limit() ->
    T1 = task:async(fun() -> one end),
    T2 = task:async(fun() -> timer:sleep(1000), two end),
    Start = erlang:monotonic_time(millisecond),
    ?assertEqual([{T1, {ok, one}}, {T2, nil}],
                 task:yield_many([T1, T2], [{limit, 1}, {timeout, 5000}])),
    ?assert(erlang:monotonic_time(millisecond) - Start < 500),
    %% A limit above the number of tasks must not wait for the timeout.
    T3 = task:async(fun() -> three end),
    Start2 = erlang:monotonic_time(millisecond),
    ?assertEqual([{T3, {ok, three}}], task:yield_many([T3], [{limit, 5}, {timeout, 5000}])),
    ?assert(erlang:monotonic_time(millisecond) - Start2 < 500),
    task:shutdown(T2).

test_yield_many_kill_task() ->
    T = task:async(fun() -> timer:sleep(infinity) end),
    ?assertEqual([{T, nil}], task:yield_many([T], [{timeout, 10}, {on_timeout, kill_task}])),
    ?assertNot(erlang:is_process_alive(T#task.pid)).

test_ignore() ->
    Parent = self(),
    T = task:async(fun() -> receive go -> Parent ! {done, self()}, result end end),
    ?assertEqual(nil, task:ignore(T)),
    {links, Links} = process_info(self(), links),
    ?assertNot(lists:member(T#task.pid, Links)),
    T#task.pid ! go,
    receive {done, _} -> ok after 1000 -> ?assert(false) end,
    timer:sleep(10),
    Ref = T#task.ref,
    ?assertEqual(nomsg, receive {Ref, _} -> gotmsg after 0 -> nomsg end),
    T2 = task:async(fun() -> 42 end),
    timer:sleep(10),
    ?assertEqual({ok, 42}, task:ignore(T2)).

test_shutdown_brutal_kill() ->
    T = task:async(fun() -> process_flag(trap_exit, true), timer:sleep(infinity) end),
    ?assertEqual(nil, task:shutdown(T, brutal_kill)),
    ?assertNot(erlang:is_process_alive(T#task.pid)).

test_late_reply_dropped() ->
    T = task:async(fun() -> timer:sleep(30), late end),
    ?assertExit({timeout, _}, task:await(T, 5)),
    timer:sleep(60),
    Ref = T#task.ref,
    ?assertEqual(nomsg, receive {Ref, _} -> gotmsg after 0 -> nomsg end).

test_child_spec() ->
    Fun = fun() -> ok end,
    ?assertMatch(#{id := task, start := {task, start_link, [Fun]}, restart := temporary},
                 task:child_spec(Fun)),
    ?assertMatch(#{start := {task, start_link, [m, f, [a]]}}, task:child_spec({m, f, [a]})).

%%%=============================================================================
%%% async_stream
%%%=============================================================================

test_async_stream() ->
    ?assertEqual([{ok, 2}, {ok, 4}, {ok, 6}],
                 task:async_stream([1, 2, 3], fun(X) -> timer:sleep(30 - X * 10), X * 2 end)),
    ?assertEqual([], task:async_stream([], fun(X) -> X end)).

test_async_stream_mfa() ->
    ?assertEqual([{ok, 11}, {ok, 12}], task:async_stream([1, 2], erlang, '+', [10])).

test_async_stream_unordered() ->
    Results = task:async_stream([1, 2, 3], fun(X) -> timer:sleep(40 - X * 10), X end,
                                [{ordered, false}]),
    ?assertEqual([{ok, 3}, {ok, 2}, {ok, 1}], Results).

test_async_stream_errors() ->
    Fun = fun(0) -> error(zero); (X) -> 10 div X end,
    ?assertEqual([{ok, 10}, {exit, zero}], task:async_stream([1, 0], Fun)),
    ?assertEqual([{ok, 10}, {exit, {0, zero}}],
                 task:async_stream([1, 0], Fun, [{zip_input_on_exit, true}])).

test_async_stream_max_concurrency() ->
    Counter = counters:new(2, []),
    Fun = fun(_) ->
        counters:add(Counter, 1, 1),
        Now = counters:get(Counter, 1),
        Now > counters:get(Counter, 2) andalso counters:put(Counter, 2, Now),
        timer:sleep(10),
        counters:sub(Counter, 1, 1)
    end,
    task:async_stream(lists:seq(1, 10), Fun, [{max_concurrency, 2}]),
    ?assert(counters:get(Counter, 2) =< 2).

test_async_stream_kill_task() ->
    Fun = fun(X) -> timer:sleep(X), X end,
    ?assertEqual([{ok, 1}, {exit, timeout}],
                 task:async_stream([1, 1000], Fun, [{timeout, 50}, {on_timeout, kill_task}])).

test_async_stream_timeout_exit() ->
    ?assertExit({timeout, {task, async_stream, [20]}},
                task:async_stream([1000], fun timer:sleep/1, [{timeout, 20}])).

%%%=============================================================================
%%% Integration tests
%%%=============================================================================

async_await_example_test() ->
    % Test the example from the module documentation
    Task = task:async(fun() ->
        timer:sleep(10),  % Simulate some work
        1 + 1
    end),
    OtherWork = 40,
    Result = OtherWork + task:await(Task),
    ?assertEqual(42, Result).

parallel_computation_test() ->
    % Test parallel computation scenario
    Data = lists:seq(1, 5),

    Tasks = [task:async(fun() ->
        timer:sleep(10),  % Simulate work
        N * N
    end) || N <- Data],

    Results = [task:await(Task) || Task <- Tasks],
    Expected = [N * N || N <- Data],
    ?assertEqual(Expected, Results).

error_handling_test() ->
    % Test that errors are properly propagated
    Task1 = task:async(fun() -> 42 end),
    Task2 = task:async(fun() -> error(computation_failed) end),

    ?assertEqual(42, task:await(Task1)),
    ?assertError(computation_failed, task:await(Task2)).