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
      fun test_linked_behavior/0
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
    {ok, Pid} = task:start_link(erlang, send, [Parent, {completed, self()}]),
    ?assert(is_pid(Pid)),
    receive
        {completed, Pid} -> ok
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
    {ok, Pid} = task:start(erlang, send, [Parent, {completed, self()}]),
    ?assert(is_pid(Pid)),
    receive
        {completed, Pid} -> ok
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
    ?assertEqual({exit, shutdown}, task:shutdown(Task, 100)).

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
    Task = task:completed(42),
    ?assertEqual(42, task:await(Task)),
    ?assertEqual({ok, 42}, task:yield(Task)).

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