%%% @doc
%%% Example counter implementation using agent.
%%% This demonstrates how to use the agent module in practice.
%%% @end
-module(counter_example).

-export([start_link/1, value/1, increment/1, decrement/1, add/2, stop/1]).

%%% @doc
%%% Starts a new counter agent with the given initial value.
%%% @end
-spec start_link(integer()) -> {ok, pid()} | {error, term()}.
start_link(InitialValue) when is_integer(InitialValue) ->
    agent:start_link(fun() -> InitialValue end).

%%% @doc
%%% Gets the current value of the counter.
%%% @end
-spec value(agent:agent()) -> integer().
value(Counter) ->
    agent:get(Counter, fun(State) -> State end).

%%% @doc
%%% Increments the counter by 1.
%%% @end
-spec increment(agent:agent()) -> ok.
increment(Counter) ->
    agent:update(Counter, fun(State) -> State + 1 end).

%%% @doc
%%% Decrements the counter by 1.
%%% @end
-spec decrement(agent:agent()) -> ok.
decrement(Counter) ->
    agent:update(Counter, fun(State) -> State - 1 end).

%%% @doc
%%% Adds the given amount to the counter.
%%% @end
-spec add(agent:agent(), integer()) -> ok.
add(Counter, Amount) when is_integer(Amount) ->
    agent:update(Counter, fun(State) -> State + Amount end).

%%% @doc
%%% Stops the counter agent.
%%% @end
-spec stop(agent:agent()) -> ok.
stop(Counter) ->
    agent:stop(Counter).