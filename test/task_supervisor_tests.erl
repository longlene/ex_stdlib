%%% @doc
%%% Test suite for the task_supervisor module.
%%% @end
-module(task_supervisor_tests).

-include_lib("eunit/include/eunit.hrl").

-export([echo/1, add/2]).

task_supervisor_test_() ->
    {foreach,
     fun setup/0,
     fun cleanup/1,
     [fun test_start_child/1,
      fun test_start_child_mfa/1,
      fun test_start_child_restart/1,
      fun test_async/1,
      fun test_async_mfa/1,
      fun test_async_raise/1,
      fun test_async_linked/1,
      fun test_async_nolink_exit/1,
      fun test_async_nolink_shutdown/1,
      fun test_async_stream/1,
      fun test_async_stream_nolink/1,
      fun test_children_and_terminate/1,
      fun test_max_children/1,
      fun test_named/1,
      fun test_callers/1]}.

setup() ->
    {ok, Sup} = task_supervisor:start_link([{max_children, 5}]),
    unlink(Sup),
    Sup.

cleanup(Sup) ->
    catch task_supervisor:stop(Sup).

echo(X) -> X.

add(X, Y) -> X + Y.

test_start_child(Sup) ->
    ?_test(begin
        Parent = self(),
        {ok, Pid} = task_supervisor:start_child(Sup, fun() -> Parent ! {ran, self()} end),
        ?assertEqual(ok, receive {ran, Pid} -> ok after 1000 -> timeout end)
    end).

test_start_child_mfa(Sup) ->
    ?_test(begin
        {ok, Pid} = task_supervisor:start_child(Sup, erlang, send, [self(), hello]),
        ?assert(is_pid(Pid)),
        ?assertEqual(hello, receive hello -> hello after 1000 -> timeout end)
    end).

test_start_child_restart(Sup) ->
    ?_test(begin
        Parent = self(),
        Counter = counters:new(1, []),
        Fun = fun() ->
                  counters:add(Counter, 1, 1),
                  case counters:get(Counter, 1) of
                      1 -> exit(crash);
                      N -> Parent ! {run, N}
                  end
              end,
        {ok, _} = task_supervisor:start_child(Sup, Fun, [{restart, transient}]),
        ?assertEqual({run, 2}, receive {run, _} = M -> M after 1000 -> timeout end)
    end).

test_async(Sup) ->
    ?_test(?assertEqual(42, task:await(task_supervisor:async(Sup, fun() -> 42 end)))).

test_async_mfa(Sup) ->
    ?_test(begin
        T1 = task_supervisor:async(Sup, ?MODULE, add, [1, 2]),
        T2 = task_supervisor:async_nolink(Sup, ?MODULE, echo, [x]),
        ?assertEqual([3, x], task:await_many([T1, T2]))
    end).

test_async_raise(Sup) ->
    ?_test(begin
        ?assertError(boom, task:await(task_supervisor:async_nolink(Sup, fun() -> error(boom) end))),
        ?assertEqual({exit, boom}, task:yield(task_supervisor:async(Sup, fun() -> error(boom) end)))
    end).

test_async_linked(Sup) ->
    ?_test(begin
        Linked = task_supervisor:async(Sup, fun() -> timer:sleep(infinity) end),
        Nolink = task_supervisor:async_nolink(Sup, fun() -> timer:sleep(infinity) end),
        {links, Links} = process_info(self(), links),
        Result = lists:sort([lists:member(P, Links) || P <- task_supervisor:children(Sup)]),
        task:shutdown(Linked, brutal_kill),
        task:shutdown(Nolink, brutal_kill),
        ?assertEqual([false, true], Result)
    end).

test_async_nolink_exit(Sup) ->
    ?_test(begin
        Parent = self(),
        Task = task_supervisor:async_nolink(Sup, fun() -> Parent ! {pid, self()}, timer:sleep(infinity) end),
        Pid = receive {pid, P} -> P end,
        exit(Pid, boom),
        ?assertEqual({exit, boom}, task:yield(Task, 1000))
    end).

test_async_nolink_shutdown(Sup) ->
    ?_test(begin
        Task = task_supervisor:async_nolink(Sup, fun() -> timer:sleep(infinity) end),
        ?assertEqual(nil, task:shutdown(Task)),
        timer:sleep(10),
        ?assertEqual([], task_supervisor:children(Sup))
    end).

test_async_stream(Sup) ->
    ?_test(begin
        ?assertEqual([{ok, 2}, {ok, 4}, {ok, 6}],
                     task_supervisor:async_stream(Sup, [1, 2, 3], fun(X) -> X * 2 end)),
        ?assertEqual([{ok, 11}, {ok, 12}],
                     task_supervisor:async_stream(Sup, [1, 2], ?MODULE, add, [10])),
        ?assertEqual([{ok, 1}, {exit, timeout}],
                     task_supervisor:async_stream(Sup, [1, 1000], fun(X) -> timer:sleep(X), X end,
                                                  [{timeout, 50}, {on_timeout, kill_task},
                                                   {max_concurrency, 2}]))
    end).

test_async_stream_nolink(Sup) ->
    ?_test(begin
        Fun = fun(0) -> exit(zero); (X) -> X end,
        ?assertEqual([{ok, 1}, {exit, zero}, {ok, 2}],
                     task_supervisor:async_stream_nolink(Sup, [1, 0, 2], Fun, [{max_concurrency, 1}]))
    end).

test_children_and_terminate(Sup) ->
    ?_test(begin
        {ok, Pid} = task_supervisor:start_child(Sup, fun() -> timer:sleep(infinity) end),
        ?assertEqual([Pid], task_supervisor:children(Sup)),
        ?assertEqual(ok, task_supervisor:terminate_child(Sup, Pid)),
        ?assertNot(erlang:is_process_alive(Pid)),
        ?assertEqual({error, not_found}, task_supervisor:terminate_child(Sup, Pid))
    end).

test_max_children(Sup) ->
    ?_test(begin
        [{ok, _} = task_supervisor:start_child(Sup, fun() -> timer:sleep(infinity) end)
         || _ <- lists:seq(1, 5)],
        ?assertEqual({error, max_children}, task_supervisor:start_child(Sup, fun() -> ok end)),
        ?assertExit({max_children, {task_supervisor, async, _}},
                    task_supervisor:async_nolink(Sup, fun() -> ok end))
    end).

test_named(_Sup) ->
    ?_test(begin
        {ok, Pid} = task_supervisor:start_link([{name, named_task_sup}]),
        unlink(Pid),
        ?assertEqual(named, task:await(task_supervisor:async(named_task_sup, fun() -> named end))),
        ?assertMatch(#{id := named_task_sup, type := supervisor},
                     task_supervisor:child_spec([{name, named_task_sup}])),
        task_supervisor:stop(named_task_sup)
    end).

test_callers(Sup) ->
    ?_test(begin
        Self = self(),
        ?assertEqual([Self], task:await(task_supervisor:async(Sup, fun() -> get('$callers') end)))
    end).
