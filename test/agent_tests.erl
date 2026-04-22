%%% @doc
%%% Test suite for the agent module.
%%% @end
-module(agent_tests).

-include_lib("eunit/include/eunit.hrl").

-export([get_and_update_helper/2]).

%%%=============================================================================
%%% Test groups
%%%=============================================================================

agent_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_start_link_with_fun/0,
      fun test_start_link_with_mfa/0,
      fun test_start_with_fun/0,
      fun test_start_with_mfa/0,
      fun test_named_agent/0,
      fun test_get_with_fun/0,
      fun test_get_with_mfa/0,
      fun test_get_and_update_with_fun/0,
      fun test_get_and_update_with_mfa/0,
      fun test_update_with_fun/0,
      fun test_update_with_mfa/0,
      fun test_cast_with_fun/0,
      fun test_cast_with_mfa/0,
      fun test_stop/0,
      fun test_concurrent_access/0,
      fun test_timeout/0,
      fun test_error_handling/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    ok.

%%%=============================================================================
%%% Basic functionality tests
%%%=============================================================================

test_start_link_with_fun() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),
    ?assert(is_pid(Pid)),
    ?assert(is_process_alive(Pid)),
    agent:stop(Pid).

test_start_link_with_mfa() ->
    {ok, Pid} = agent:start_link(erlang, '+', [40, 2], []),
    ?assert(is_pid(Pid)),
    ?assert(is_process_alive(Pid)),
    agent:stop(Pid).

test_start_with_fun() ->
    {ok, Pid} = agent:start(fun() -> 42 end),
    ?assert(is_pid(Pid)),
    ?assert(is_process_alive(Pid)),
    agent:stop(Pid).

test_start_with_mfa() ->
    {ok, Pid} = agent:start(erlang, '+', [40, 2], []),
    ?assert(is_pid(Pid)),
    ?assert(is_process_alive(Pid)),
    agent:stop(Pid).

test_named_agent() ->
    {ok, _Pid} = agent:start_link(fun() -> test_state end, [{name, {local, test_agent}}]),
    ?assertEqual(test_state, agent:get(test_agent, fun(State) -> State end)),
    agent:stop(test_agent).

test_get_with_fun() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),
    ?assertEqual(42, agent:get(Pid, fun(State) -> State end)),
    ?assertEqual(84, agent:get(Pid, fun(State) -> State * 2 end)),
    agent:stop(Pid).

test_get_with_mfa() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),
    ?assertEqual(84, agent:get(Pid, erlang, '*', [2], 5000)),
    agent:stop(Pid).

test_get_and_update_with_fun() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),

    % Test normal case
    ?assertEqual(42, agent:get_and_update(Pid, fun(State) -> {State, State + 1} end)),
    ?assertEqual(43, agent:get(Pid, fun(State) -> State end)),

    % Test with new value
    ?assertEqual(43, agent:get_and_update(Pid, fun(State) -> {State, State * 2} end)),
    ?assertEqual(86, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

test_get_and_update_with_mfa() ->
    {ok, Pid} = agent:start_link(fun() -> 10 end),

    % Create a helper module function for testing
    Result = agent:get_and_update(Pid, ?MODULE, get_and_update_helper, [5], 5000),
    ?assertEqual(10, Result),
    ?assertEqual(15, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

%% Helper function for get_and_update_with_mfa test
get_and_update_helper(State, Inc) ->
    {State, State + Inc}.

test_update_with_fun() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),

    ?assertEqual(ok, agent:update(Pid, fun(State) -> State + 1 end)),
    ?assertEqual(43, agent:get(Pid, fun(State) -> State end)),

    ?assertEqual(ok, agent:update(Pid, fun(State) -> State * 2 end)),
    ?assertEqual(86, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

test_update_with_mfa() ->
    {ok, Pid} = agent:start_link(fun() -> 10 end),

    ?assertEqual(ok, agent:update(Pid, erlang, '+', [5], 5000)),
    ?assertEqual(15, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

test_cast_with_fun() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),

    ?assertEqual(ok, agent:cast(Pid, fun(State) -> State + 1 end)),

    % Wait a bit for the cast to be processed
    timer:sleep(10),
    ?assertEqual(43, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

test_cast_with_mfa() ->
    {ok, Pid} = agent:start_link(fun() -> 10 end),

    ?assertEqual(ok, agent:cast(Pid, erlang, '+', [5])),

    % Wait a bit for the cast to be processed
    timer:sleep(10),
    ?assertEqual(15, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

test_stop() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),
    ?assert(is_process_alive(Pid)),

    ?assertEqual(ok, agent:stop(Pid)),

    % Wait a bit for the process to terminate
    timer:sleep(10),
    ?assertNot(is_process_alive(Pid)).

%%%=============================================================================
%%% Advanced tests
%%%=============================================================================

test_concurrent_access() ->
    {ok, Pid} = agent:start_link(fun() -> 0 end),

    % Start multiple processes that increment the counter
    NumProcs = 100,
    Parent = self(),

    Procs = [spawn(fun() ->
                      agent:update(Pid, fun(State) -> State + 1 end),
                      Parent ! {done, self()}
                  end) || _ <- lists:seq(1, NumProcs)],

    % Wait for all processes to complete
    [receive {done, P} -> ok end || P <- Procs],

    % Check final value
    FinalValue = agent:get(Pid, fun(State) -> State end),
    ?assertEqual(NumProcs, FinalValue),

    agent:stop(Pid).

test_timeout() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),

    % Test that a normal operation doesn't timeout
    ?assertEqual(42, agent:get(Pid, fun(State) -> State end, 1000)),

    % Test with a very short timeout on a potentially slow operation
    try
        agent:get(Pid, fun(State) ->
                          timer:sleep(100),
                          State
                      end, 50),
        ?assert(false) % Should not reach here
    catch
        exit:{timeout, _} ->
            ?assert(true) % Expected timeout
    end,

    agent:stop(Pid).

test_error_handling() ->
    {ok, Pid} = agent:start_link(fun() -> 42 end),

    % Test get_and_update with bad return value
    try
        agent:get_and_update(Pid, fun(_State) -> bad_return end),
        ?assert(false) % Should not reach here
    catch
        exit:{{bad_return_value, bad_return}, _} ->
            ?assert(true) % Expected error
    end,

    % Agent should still be alive and functional after the error
    ?assertEqual(42, agent:get(Pid, fun(State) -> State end)),

    agent:stop(Pid).

%%%=============================================================================
%%% Integration tests
%%%=============================================================================

counter_example_test() ->
    % Test the counter example from the module documentation
    {ok, _Pid} = agent:start_link(fun() -> 0 end, [{name, {local, counter_test}}]),

    % Test initial value
    ?assertEqual(0, agent:get(counter_test, fun(State) -> State end)),

    % Test increment
    ?assertEqual(ok, agent:update(counter_test, fun(State) -> State + 1 end)),
    ?assertEqual(1, agent:get(counter_test, fun(State) -> State end)),

    % Test another increment
    ?assertEqual(ok, agent:update(counter_test, fun(State) -> State + 1 end)),
    ?assertEqual(2, agent:get(counter_test, fun(State) -> State end)),

    agent:stop(counter_test).

state_isolation_test() ->
    % Test that different agents maintain separate state
    {ok, Pid1} = agent:start_link(fun() -> agent1_state end),
    {ok, Pid2} = agent:start_link(fun() -> agent2_state end),

    ?assertEqual(agent1_state, agent:get(Pid1, fun(State) -> State end)),
    ?assertEqual(agent2_state, agent:get(Pid2, fun(State) -> State end)),

    % Update one agent
    agent:update(Pid1, fun(_State) -> updated_agent1 end),

    % Check that only the updated agent changed
    ?assertEqual(updated_agent1, agent:get(Pid1, fun(State) -> State end)),
    ?assertEqual(agent2_state, agent:get(Pid2, fun(State) -> State end)),

    agent:stop(Pid1),
    agent:stop(Pid2).