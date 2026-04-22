%%% @doc
%%% Test supervisor module for dynamic_supervisor tests.
%%% @end
-module(test_supervisor).

-behaviour(supervisor).

%% API
-export([start_link/0]).

%% Supervisor callbacks
-export([init/1]).

%%% @doc
%%% Starts the supervisor.
%%% @end
-spec start_link() -> {ok, pid()} | {error, term()}.
start_link() ->
    supervisor:start_link(?MODULE, []).

%%% @doc
%%% Supervisor callback.
%%% @end
-spec init([]) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init([]) ->
    SupFlags = #{
        strategy => one_for_one,
        intensity => 1,
        period => 5
    },
    {ok, {SupFlags, []}}.