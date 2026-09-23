%%% @doc
%%% A supervisor for dynamically spawned tasks, inspired by Elixir's
%%% Task.Supervisor.
%%%
%%% A task supervisor is a dynamic_supervisor whose children are tasks.
%%% Tasks started with async/2 and async_nolink/2 return a task that works
%%% with the functions of the task module (await/2, yield/2, shutdown/2...).
%%%
%%% ```
%%% {ok, Sup} = task_supervisor:start_link([{name, my_task_sup}]),
%%%
%%% %% Fire and forget
%%% {ok, _Pid} = task_supervisor:start_child(my_task_sup, fun() -> do_work() end),
%%%
%%% %% Not linked to the caller: a crash in the task does not take it down
%%% Task = task_supervisor:async_nolink(my_task_sup, fun() -> fetch() end),
%%% case task:yield(Task, 1000) of
%%%     {ok, Result} -> Result;
%%%     {exit, Reason} -> {error, Reason};
%%%     nil -> task:shutdown(Task), {error, timeout}
%%% end.
%%% '''
%%%
%%% Like task:async/1, an exception raised by the task function is sent
%%% back to the caller: await re-raises it and yield returns
%%% `{exit, Reason}'. If the task process itself exits, the caller of an
%%% async/2 task exits too (it is linked), while the caller of an
%%% async_nolink/2 task sees the exit through await/yield.
%%% @end
-module(task_supervisor).

%% API
-export([start_link/0, start_link/1, child_spec/1]).
-export([start_child/2, start_child/3, start_child/4, start_child/5]).
-export([async/2, async/3, async/4, async/5]).
-export([async_nolink/2, async_nolink/3, async_nolink/4, async_nolink/5]).
-export([async_stream/3, async_stream/4, async_stream/5, async_stream/6]).
-export([async_stream_nolink/3, async_stream_nolink/4, async_stream_nolink/5,
         async_stream_nolink/6]).
-export([children/1, terminate_child/2, stop/1]).

%% Internal: started by the supervisor process
-export([start_task/5, run_child/4]).

-type supervisor() :: pid() | atom() | {atom(), node()} | {global, term()} | {via, module(), term()}.
-type start_option() :: {name, atom() | {local, atom()} | {global, term()} | {via, module(), term()}}
                      | {max_restarts, non_neg_integer()}
                      | {max_seconds, pos_integer()}
                      | {max_children, non_neg_integer() | infinity}.
-type child_option() :: {restart, permanent | transient | temporary}
                      | {shutdown, brutal_kill | timeout()}.
-type async_option() :: {shutdown, brutal_kill | timeout()}.

-export_type([supervisor/0, start_option/0, child_option/0, async_option/0]).

%%% @doc
%%% Starts an unnamed task supervisor.
%%% @end
-spec start_link() -> {ok, pid()} | {error, term()}.
start_link() ->
    start_link([]).

%%% @doc
%%% Starts a task supervisor linked to the caller.
%%%
%%% Options: `name' (an atom or a `{local, _}', `{global, _}' or
%%% `{via, _, _}' tuple), `max_restarts' (default 3), `max_seconds'
%%% (default 5) and `max_children' (default `infinity').
%%% @end
-spec start_link([start_option()]) -> {ok, pid()} | {error, term()}.
start_link(Opts) when is_list(Opts) ->
    SupOpts = [{strategy, one_for_one} | proplists:delete(name, Opts)],
    case proplists:get_value(name, Opts) of
        undefined -> dynamic_supervisor:start_link(SupOpts);
        Name when is_atom(Name) -> dynamic_supervisor:start_link({local, Name}, SupOpts);
        Name -> dynamic_supervisor:start_link(Name, SupOpts)
    end.

%%% @doc
%%% Returns a child specification to start a task supervisor under a
%%% supervisor, with the same options as start_link/1.
%%% @end
-spec child_spec([start_option()]) -> supervisor:child_spec().
child_spec(Opts) ->
    Id = case proplists:get_value(name, Opts) of
        undefined -> ?MODULE;
        Name -> Name
    end,
    #{id => Id, start => {?MODULE, start_link, [Opts]}, type => supervisor}.

%%% @doc
%%% Starts a task as a child of the supervisor, with default options.
%%% @end
-spec start_child(supervisor(), fun(() -> term())) -> {ok, pid()} | {error, term()}.
start_child(Sup, Fun) ->
    start_child(Sup, Fun, []).

%%% @doc
%%% Starts a task as a child of the supervisor. The task is not linked to
%%% the caller and its result is discarded.
%%%
%%% Options: `restart' (default `temporary') and `shutdown' (default
%%% 5000). Returns `{error, max_children}' when the supervisor is full.
%%% @end
-spec start_child(supervisor(), fun(() -> term()), [child_option()]) -> {ok, pid()} | {error, term()}.
start_child(Sup, Fun, Opts) when is_function(Fun, 0), is_list(Opts) ->
    start_child(Sup, erlang, apply, [Fun, []], Opts).

%%% @doc
%%% Like start_child/3 with `Module:Function(Args...)' and default options.
%%% @end
-spec start_child(supervisor(), module(), atom(), [term()]) -> {ok, pid()} | {error, term()}.
start_child(Sup, Module, Function, Args) ->
    start_child(Sup, Module, Function, Args, []).

%%% @doc
%%% Like start_child/3 with `Module:Function(Args...)'.
%%% @end
-spec start_child(supervisor(), module(), atom(), [term()], [child_option()]) ->
    {ok, pid()} | {error, term()}.
start_child(Sup, Module, Function, Args, Opts)
  when is_atom(Module), is_atom(Function), is_list(Args), is_list(Opts) ->
    Restart = proplists:get_value(restart, Opts, temporary),
    lists:member(Restart, [permanent, transient, temporary]) orelse error({badarg, {restart, Restart}}),
    start(Sup, child, Module, Function, Args, Restart, shutdown_opt(Opts)).

%%% @doc
%%% Starts a task under the supervisor that must be awaited on, with
%%% default options.
%%% @end
-spec async(supervisor(), fun(() -> term())) -> task:task().
async(Sup, Fun) ->
    async(Sup, Fun, []).

%%% @doc
%%% Starts a task under the supervisor that must be awaited on.
%%%
%%% The task is linked to and monitored by the caller, as with
%%% task:async/1. Accepts the `shutdown' option (default 5000).
%%% @end
-spec async(supervisor(), fun(() -> term()), [async_option()]) -> task:task().
async(Sup, Fun, Opts) when is_function(Fun, 0), is_list(Opts) ->
    async(Sup, erlang, apply, [Fun, []], Opts).

%%% @doc
%%% Like async/3 with `Module:Function(Args...)' and default options.
%%% @end
-spec async(supervisor(), module(), atom(), [term()]) -> task:task().
async(Sup, Module, Function, Args) ->
    async(Sup, Module, Function, Args, []).

%%% @doc
%%% Like async/3 with `Module:Function(Args...)'.
%%% @end
-spec async(supervisor(), module(), atom(), [term()], [async_option()]) -> task:task().
async(Sup, Module, Function, Args, Opts)
  when is_atom(Module), is_atom(Function), is_list(Args), is_list(Opts) ->
    start_async(Sup, true, Module, Function, Args, Opts).

%%% @doc
%%% Starts a task under the supervisor that can be awaited on, but is
%%% not linked to the caller, with default options.
%%% @end
-spec async_nolink(supervisor(), fun(() -> term())) -> task:task().
async_nolink(Sup, Fun) ->
    async_nolink(Sup, Fun, []).

%%% @doc
%%% Starts a task under the supervisor that can be awaited on, but is
%%% not linked to the caller.
%%%
%%% If the task process exits, await/2 exits and yield/2 returns
%%% `{exit, Reason}' instead of the caller crashing. Accepts the
%%% `shutdown' option (default 5000).
%%% @end
-spec async_nolink(supervisor(), fun(() -> term()), [async_option()]) -> task:task().
async_nolink(Sup, Fun, Opts) when is_function(Fun, 0), is_list(Opts) ->
    async_nolink(Sup, erlang, apply, [Fun, []], Opts).

%%% @doc
%%% Like async_nolink/3 with `Module:Function(Args...)' and default options.
%%% @end
-spec async_nolink(supervisor(), module(), atom(), [term()]) -> task:task().
async_nolink(Sup, Module, Function, Args) ->
    async_nolink(Sup, Module, Function, Args, []).

%%% @doc
%%% Like async_nolink/3 with `Module:Function(Args...)'.
%%% @end
-spec async_nolink(supervisor(), module(), atom(), [term()], [async_option()]) -> task:task().
async_nolink(Sup, Module, Function, Args, Opts)
  when is_atom(Module), is_atom(Function), is_list(Args), is_list(Opts) ->
    start_async(Sup, false, Module, Function, Args, Opts).

%%% @doc
%%% Runs `Fun' concurrently on each element of `List' under the
%%% supervisor, with default options. See task:async_stream/3.
%%% @end
-spec async_stream(supervisor(), list(), fun((term()) -> term())) -> [{ok, term()} | {exit, term()}].
async_stream(Sup, List, Fun) ->
    async_stream(Sup, List, Fun, []).

%%% @doc
%%% Runs `Fun' concurrently on each element of `List' under the
%%% supervisor. The tasks are linked to the caller.
%%%
%%% Accepts the options of task:async_stream/3 plus `shutdown'.
%%% @end
-spec async_stream(supervisor(), list(), fun((term()) -> term()), [task:stream_option() | async_option()]) ->
    [{ok, term()} | {exit, term()}].
async_stream(Sup, List, Fun, Opts) when is_function(Fun, 1) ->
    stream(Sup, true, List, erlang, apply, fun(Elem) -> [Fun, [Elem]] end, Opts).

%%% @doc
%%% Like async_stream/4 with `Module:Function(Elem, Args...)' and
%%% default options.
%%% @end
-spec async_stream(supervisor(), list(), module(), atom(), [term()]) -> [{ok, term()} | {exit, term()}].
async_stream(Sup, List, Module, Function, Args) ->
    async_stream(Sup, List, Module, Function, Args, []).

%%% @doc
%%% Like async_stream/4 with `Module:Function(Elem, Args...)'.
%%% @end
-spec async_stream(supervisor(), list(), module(), atom(), [term()],
                   [task:stream_option() | async_option()]) -> [{ok, term()} | {exit, term()}].
async_stream(Sup, List, Module, Function, Args, Opts) ->
    stream(Sup, true, List, Module, Function, fun(Elem) -> [Elem | Args] end, Opts).

%%% @doc
%%% Like async_stream/3, but the tasks are not linked to the caller.
%%% @end
-spec async_stream_nolink(supervisor(), list(), fun((term()) -> term())) -> [{ok, term()} | {exit, term()}].
async_stream_nolink(Sup, List, Fun) ->
    async_stream_nolink(Sup, List, Fun, []).

%%% @doc
%%% Like async_stream/4, but the tasks are not linked to the caller, so
%%% a task process that exits is reported as `{exit, Reason}'.
%%% @end
-spec async_stream_nolink(supervisor(), list(), fun((term()) -> term()),
                          [task:stream_option() | async_option()]) -> [{ok, term()} | {exit, term()}].
async_stream_nolink(Sup, List, Fun, Opts) when is_function(Fun, 1) ->
    stream(Sup, false, List, erlang, apply, fun(Elem) -> [Fun, [Elem]] end, Opts).

%%% @doc
%%% Like async_stream_nolink/4 with `Module:Function(Elem, Args...)' and
%%% default options.
%%% @end
-spec async_stream_nolink(supervisor(), list(), module(), atom(), [term()]) ->
    [{ok, term()} | {exit, term()}].
async_stream_nolink(Sup, List, Module, Function, Args) ->
    async_stream_nolink(Sup, List, Module, Function, Args, []).

%%% @doc
%%% Like async_stream_nolink/4 with `Module:Function(Elem, Args...)'.
%%% @end
-spec async_stream_nolink(supervisor(), list(), module(), atom(), [term()],
                          [task:stream_option() | async_option()]) -> [{ok, term()} | {exit, term()}].
async_stream_nolink(Sup, List, Module, Function, Args, Opts) ->
    stream(Sup, false, List, Module, Function, fun(Elem) -> [Elem | Args] end, Opts).

%%% @doc
%%% Returns the pids of all tasks running under the supervisor.
%%% @end
-spec children(supervisor()) -> [pid()].
children(Sup) ->
    [Pid || {_, Pid, _, _} <- dynamic_supervisor:which_children(Sup), is_pid(Pid)].

%%% @doc
%%% Terminates the task with the given pid.
%%% @end
-spec terminate_child(supervisor(), pid()) -> ok | {error, not_found}.
terminate_child(Sup, Pid) when is_pid(Pid) ->
    dynamic_supervisor:terminate_child(Sup, Pid).

%%% @doc
%%% Stops the supervisor, shutting down all its tasks.
%%% @end
-spec stop(supervisor()) -> ok.
stop(Sup) ->
    dynamic_supervisor:stop(Sup).

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

%% @private
%% Runs in the supervisor process to start one child task.
-spec start_task(child | async, pid(), module(), atom(), [term()]) -> {ok, pid()}.
start_task(child, Owner, Module, Function, Args) ->
    {ok, proc_lib:spawn_link(?MODULE, run_child, [Owner, Module, Function, Args])};
start_task(async, Owner, Module, Function, Args) ->
    {ok, proc_lib:spawn_link(task, run_after_ref, [Owner, Module, Function, Args])}.

%% @private
-spec run_child(pid(), module(), atom(), [term()]) -> term().
run_child(Owner, Module, Function, Args) ->
    put('$callers', [Owner]),
    apply(Module, Function, Args).

start(Sup, Kind, Module, Function, Args, Restart, Shutdown) ->
    Spec = #{id => undefined,
             start => {?MODULE, start_task, [Kind, self(), Module, Function, Args]},
             restart => Restart,
             shutdown => Shutdown,
             type => worker,
             modules => [Module]},
    dynamic_supervisor:start_child(Sup, Spec).

start_async(Sup, Link, Module, Function, Args, Opts) ->
    case start(Sup, async, Module, Function, Args, temporary, shutdown_opt(Opts)) of
        {ok, Pid} -> task:attach(Pid, Link, {Module, Function, length(Args)});
        {error, Reason} -> exit({Reason, {?MODULE, async, [Sup]}})
    end.

stream(Sup, Link, List, Module, Function, ArgsFun, Opts) ->
    Shutdown = shutdown_opt(Opts),
    Spawn = fun(M, F, A) ->
                case start(Sup, async, M, F, A, temporary, Shutdown) of
                    {ok, Pid} ->
                        task:attach(Pid, Link, {M, F, length(A)});
                    {error, Reason} ->
                        exit({Reason, {?MODULE, async_stream, [Sup]}})
                end
            end,
    task:stream(List, Module, Function, ArgsFun, proplists:delete(shutdown, Opts), Spawn).

shutdown_opt(Opts) ->
    Shutdown = proplists:get_value(shutdown, Opts, 5000),
    (Shutdown =:= brutal_kill orelse Shutdown =:= infinity orelse
     (is_integer(Shutdown) andalso Shutdown >= 0)) orelse error({badarg, {shutdown, Shutdown}}),
    Shutdown.
