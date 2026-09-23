%%% @doc
%%% Conveniences for spawning and awaiting tasks.
%%%
%%% Tasks are processes meant to execute one particular
%%% action throughout their lifetime, often with little or no
%%% communication with other processes. The most common use case
%%% for tasks is to convert sequential code into concurrent code
%%% by computing a value asynchronously:
%%%
%%% ```
%%% Task = task:async(fun() -> do_some_work() end),
%%% Res = do_some_other_work(),
%%% Res + task:await(Task).
%%% '''
%%%
%%% Tasks spawned with async/1 can be awaited on by their caller
%%% process (and only their caller) as shown in the example above.
%%% They are implemented by spawning a process that sends a message
%%% to the caller once the given computation is performed.
%%%
%%% == async and await ==
%%%
%%% When invoked, async/1 creates a new process that is linked to
%%% and monitored by the caller. Once the task action finishes, a
%%% message is sent to the caller with the result.
%%%
%%% await/2 is used to read the message sent by the task.
%%%
%%% There are two important things to consider when using async:
%%%
%%% 1. If you are using async tasks, you **must await** a reply
%%%    as they are *always* sent. If you are not expecting a reply,
%%%    consider using start_link/1 as detailed below.
%%%
%%% 2. Async tasks link the caller and the spawned process. This
%%%    means that, if the caller crashes, the task will crash
%%%    too and vice-versa. This is on purpose: if the process
%%%    meant to receive the result no longer exists, there is
%%%    no purpose in completing the computation.
%%%
%%% Unlike Elixir, an exception raised inside the task function does
%%% not crash the task process. It is sent back to the caller instead,
%%% where await/2 re-raises it and yield/2 returns `{exit, Reason}'.
%%%
%%% Replies are sent to a monitor alias, so once a task has been
%%% awaited, ignored or shut down, late replies are dropped instead
%%% of piling up in the caller's mailbox.
%%%
%%% == Tasks are processes ==
%%%
%%% Tasks are processes and so data will need to be completely copied
%%% to them. Consider extracting only the necessary data before creating
%%% the task, or move the data loading altogether to the task.
%%%
%%% @end
-module(task).

%% API
-export([async/1, async/3]).
-export([await/1, await/2, await_many/1, await_many/2]).
-export([yield/1, yield/2, yield_many/1, yield_many/2]).
-export([async_stream/2, async_stream/3, async_stream/4, async_stream/5]).
-export([start_link/1, start_link/3]).
-export([start/1, start/3]).
-export([child_spec/1]).
-export([shutdown/1, shutdown/2]).
-export([ignore/1]).
-export([completed/1]).

%% Internal API used by task_supervisor
-export([run_after_ref/4, attach/3, stream/6]).

%% Types
-record(task, {
    pid :: pid() | undefined,
    ref :: reference(),
    owner :: pid(),
    mfa :: mfa()
}).

-opaque task() :: #task{}.
-type task_fun() :: fun(() -> term()).
-type yield_result() :: {ok, term()} | {exit, term()} | nil.
-type stream_option() :: {max_concurrency, pos_integer()}
                       | {ordered, boolean()}
                       | {timeout, timeout()}
                       | {on_timeout, exit | kill_task}
                       | {zip_input_on_exit, boolean()}.
-type yield_many_option() :: {limit, pos_integer()}
                           | {timeout, timeout()}
                           | {on_timeout, nothing | ignore | kill_task}.

-export_type([task/0, stream_option/0, yield_many_option/0]).

%% Tag used by the task process to report an exception to its owner.
-define(RAISE, '$task_raise').

%%% @doc
%%% Starts a task that must be awaited on.
%%%
%%% This function spawns a new process linked to and monitored by the
%%% caller that will execute the given function. A task record is returned
%%% containing the information needed to await the result.
%%%
%%% == Example ==
%%%
%%% ```
%%% Task = task:async(fun() -> 1 + 1 end),
%%% 2 = task:await(Task).
%%% '''
%%% @end
-spec async(task_fun()) -> task().
async(Fun) when is_function(Fun, 0) ->
    async(erlang, apply, [Fun, []]).

%%% @doc
%%% Starts a task that must be awaited on with the given module, function, and arguments.
%%%
%%% Similar to async/1 except the function to be started is
%%% specified by the given Module, Function, and Args.
%%% The Module, Function, and its arity are stored as
%%% a tuple in the mfa field for reflection purposes.
%%% @end
-spec async(module(), atom(), [term()]) -> task().
async(Module, Function, Args) when is_atom(Module), is_atom(Function), is_list(Args) ->
    spawn_task(Module, Function, Args).

%%% @doc
%%% Awaits a task reply and returns the result, with a timeout of 5000 ms.
%%% @end
-spec await(task()) -> term().
await(Task) ->
    await(Task, 5000).

%%% @doc
%%% Awaits a task reply and returns the result.
%%%
%%% If the task raised an exception, it is re-raised in the caller with
%%% the same class, reason and stacktrace. If the task process exits,
%%% the caller exits with `{Reason, {task, await, [Task, Timeout]}}'.
%%% If the timeout is exceeded, the caller exits with
%%% `{timeout, {task, await, [Task, Timeout]}}'.
%%%
%%% This function can only be called by the process that started the task.
%%% @end
-spec await(task(), timeout()) -> term().
await(#task{ref = Ref} = Task, Timeout) ->
    check_owner(Task, await, [Task, Timeout]),
    receive
        {Ref, Reply} ->
            demonitor(Ref, [flush]),
            unwrap(Reply);
        {'DOWN', Ref, process, _, Reason} ->
            exit({Reason, {task, await, [Task, Timeout]}})
    after Timeout ->
        demonitor(Ref, [flush]),
        exit({timeout, {task, await, [Task, Timeout]}})
    end.

%%% @doc
%%% Awaits replies from multiple tasks, with a timeout of 5000 ms.
%%% @end
-spec await_many([task()]) -> [term()].
await_many(Tasks) ->
    await_many(Tasks, 5000).

%%% @doc
%%% Awaits replies from multiple tasks and returns them in the order
%%% of the given tasks.
%%%
%%% The timeout applies to all tasks together. If any task raises,
%%% the exception is re-raised in the caller; if any task process exits
%%% or the timeout is exceeded, the caller exits. In both cases the
%%% remaining tasks are demonitored, but not shut down.
%%% @end
-spec await_many([task()], timeout()) -> [term()].
await_many(Tasks, Timeout) ->
    Awaiting = maps:from_list(
        [begin check_owner(T, await_many, [Tasks, Timeout]), {Ref, true} end
         || #task{ref = Ref} = T <- Tasks]),
    TimeoutRef = make_ref(),
    TimerRef = start_timer(Timeout, TimeoutRef),
    try
        await_many_loop(Tasks, Timeout, Awaiting, #{}, TimeoutRef)
    after
        cancel_timer(TimerRef, TimeoutRef)
    end.

await_many_loop(Tasks, _Timeout, Awaiting, Replies, _TimeoutRef)
  when map_size(Awaiting) =:= 0 ->
    [unwrap(maps:get(Ref, Replies)) || #task{ref = Ref} <- Tasks];
await_many_loop(Tasks, Timeout, Awaiting, Replies, TimeoutRef) ->
    receive
        TimeoutRef ->
            demonitor_all(Awaiting),
            exit({timeout, {task, await_many, [Tasks, Timeout]}});
        {'DOWN', Ref, process, _, Reason} when is_map_key(Ref, Awaiting) ->
            demonitor_all(Awaiting),
            exit({Reason, {task, await_many, [Tasks, Timeout]}});
        {Ref, Reply} when is_map_key(Ref, Awaiting) ->
            demonitor(Ref, [flush]),
            case Reply of
                {?RAISE, _, _, _} ->
                    demonitor_all(maps:remove(Ref, Awaiting)),
                    unwrap(Reply);
                _ ->
                    ok
            end,
            await_many_loop(Tasks, Timeout, maps:remove(Ref, Awaiting),
                            Replies#{Ref => Reply}, TimeoutRef)
    end.

%%% @doc
%%% Yields to a task, with a timeout of 5000 ms.
%%% @end
-spec yield(task()) -> yield_result().
yield(Task) ->
    yield(Task, 5000).

%%% @doc
%%% Temporarily blocks the caller waiting for a task reply.
%%%
%%% Returns `{ok, Reply}' if the reply is received, `nil' if no reply
%%% arrived within the timeout, and `{exit, Reason}' if the task raised
%%% or its process already exited. On `nil' the task keeps running and
%%% can be yielded again, awaited, ignored or shut down.
%%% @end
-spec yield(task(), timeout()) -> yield_result().
yield(#task{ref = Ref} = Task, Timeout) ->
    check_owner(Task, yield, [Task, Timeout]),
    receive
        {Ref, Reply} ->
            demonitor(Ref, [flush]),
            to_yield_result(Reply);
        {'DOWN', Ref, process, _, Reason} ->
            {exit, Reason}
    after Timeout ->
        nil
    end.

%%% @doc
%%% Yields to multiple tasks, with a timeout of 5000 ms.
%%% @end
-spec yield_many([task()]) -> [{task(), yield_result()}].
yield_many(Tasks) ->
    yield_many(Tasks, []).

%%% @doc
%%% Yields to multiple tasks in the given time interval.
%%%
%%% Returns a list of `{Task, Result}' tuples in the order of the given
%%% tasks, where Result is as in yield/2. The second argument is either
%%% a timeout or a list of options:
%%%
%%% <ul>
%%% <li>`limit' - stop waiting once this many tasks have replied or exited.
%%%     Defaults to the number of tasks.</li>
%%% <li>`timeout' - the maximum time to wait. Defaults to 5000.</li>
%%% <li>`on_timeout' - what to do with the tasks that did not reply when
%%%     the timeout is reached: `nothing' (default), `ignore' or
%%%     `kill_task'.</li>
%%% </ul>
%%% @end
-spec yield_many([task()], timeout() | [yield_many_option()]) -> [{task(), yield_result()}].
yield_many(Tasks, Timeout) when is_integer(Timeout); Timeout =:= infinity ->
    yield_many(Tasks, [{timeout, Timeout}]);
yield_many(Tasks, Opts) when is_list(Opts) ->
    Refs = maps:from_list(
        [begin check_owner(T, yield_many, [Tasks, Opts]), {Ref, nil} end
         || #task{ref = Ref} = T <- Tasks]),
    OnTimeout = proplists:get_value(on_timeout, Opts, nothing),
    Timeout = proplists:get_value(timeout, Opts, 5000),
    Limit = min(proplists:get_value(limit, Opts, map_size(Refs)), map_size(Refs)),
    TimeoutRef = make_ref(),
    TimerRef = start_timer(Timeout, TimeoutRef),
    {TimedOut, Results} = yield_many_loop(Limit, Refs, TimeoutRef),
    cancel_timer(TimerRef, TimeoutRef),
    [{Task, case maps:get(Ref, Results) of
                nil when TimedOut, OnTimeout =:= kill_task -> shutdown(Task, brutal_kill);
                nil when TimedOut, OnTimeout =:= ignore -> ignore(Task);
                Result -> Result
            end}
     || #task{ref = Ref} = Task <- Tasks].

yield_many_loop(0, Refs, _TimeoutRef) ->
    {false, Refs};
yield_many_loop(Limit, Refs, TimeoutRef) ->
    receive
        {Ref, Reply} when is_map_key(Ref, Refs) ->
            demonitor(Ref, [flush]),
            yield_many_loop(Limit - 1, Refs#{Ref := to_yield_result(Reply)}, TimeoutRef);
        {'DOWN', Ref, process, _, Reason} when is_map_key(Ref, Refs) ->
            yield_many_loop(Limit - 1, Refs#{Ref := {exit, Reason}}, TimeoutRef);
        TimeoutRef ->
            {true, Refs}
    end.

%%% @doc
%%% Runs `Fun' concurrently on each element of `List' with default options.
%%% @end
-spec async_stream(list(), fun((term()) -> term())) -> [{ok, term()} | {exit, term()}].
async_stream(List, Fun) ->
    async_stream(List, Fun, []).

%%% @doc
%%% Runs `Fun' concurrently on each element of `List'.
%%%
%%% Each element is processed by its own task, linked to and monitored by
%%% the caller. Unlike Elixir, which returns a lazy stream, this function
%%% runs eagerly and returns the list of results: `{ok, Value}' for each
%%% successful task and `{exit, Reason}' for each task that raised or
%%% exited (`{exit, {Element, Reason}}' with `zip_input_on_exit').
%%%
%%% Options:
%%% <ul>
%%% <li>`max_concurrency' - the maximum number of tasks running at the
%%%     same time. Defaults to `erlang:system_info(schedulers_online)'.</li>
%%% <li>`ordered' - whether results are returned in input order.
%%%     Defaults to `true'.</li>
%%% <li>`timeout' - the maximum time, in milliseconds or `infinity', each
%%%     task is allowed to run. Defaults to 5000.</li>
%%% <li>`on_timeout' - `exit' (default) makes the caller exit with
%%%     `{timeout, {task, async_stream, [Timeout]}}' after killing all
%%%     running tasks; `kill_task' kills only the task that timed out and
%%%     reports `{exit, timeout}' for it.</li>
%%% <li>`zip_input_on_exit' - include the input element in exit results.
%%%     Defaults to `false'.</li>
%%% </ul>
%%% @end
-spec async_stream(list(), fun((term()) -> term()), [stream_option()]) ->
    [{ok, term()} | {exit, term()}].
async_stream(List, Fun, Opts) when is_list(List), is_function(Fun, 1), is_list(Opts) ->
    stream(List, erlang, apply, fun(Elem) -> [Fun, [Elem]] end, Opts, fun spawn_task/3).

%%% @doc
%%% Like async_stream/5 with default options.
%%% @end
-spec async_stream(list(), module(), atom(), [term()]) -> [{ok, term()} | {exit, term()}].
async_stream(List, Module, Function, Args) ->
    async_stream(List, Module, Function, Args, []).

%%% @doc
%%% Runs `Module:Function(Elem, Args...)' concurrently on each element of `List'.
%%%
%%% Each element is prepended to `Args'. See async_stream/3 for options
%%% and the returned value.
%%% @end
-spec async_stream(list(), module(), atom(), [term()], [stream_option()]) ->
    [{ok, term()} | {exit, term()}].
async_stream(List, Module, Function, Args, Opts)
  when is_list(List), is_atom(Module), is_atom(Function), is_list(Args), is_list(Opts) ->
    stream(List, Module, Function, fun(Elem) -> [Elem | Args] end, Opts, fun spawn_task/3).

%%% @doc
%%% Starts a task as part of a supervision tree with the given function.
%%%
%%% The task is linked to the caller and its result cannot be awaited.
%%% It's meant for fire-and-forget operations under a supervisor.
%%% @end
-spec start_link(task_fun()) -> {ok, pid()}.
start_link(Fun) when is_function(Fun, 0) ->
    start_link(erlang, apply, [Fun, []]).

%%% @doc
%%% Starts a task as part of a supervision tree with the given
%%% module, function, and arguments.
%%% @end
-spec start_link(module(), atom(), [term()]) -> {ok, pid()}.
start_link(Module, Function, Args) when is_atom(Module), is_atom(Function), is_list(Args) ->
    {ok, proc_lib:spawn_link(Module, Function, Args)}.

%%% @doc
%%% Starts a task with the given function.
%%%
%%% The task is not linked to the caller. This should only be used when
%%% the task is used for side-effects (like I/O) and you have no interest
%%% in its results nor if it completes successfully.
%%% @end
-spec start(task_fun()) -> {ok, pid()}.
start(Fun) when is_function(Fun, 0) ->
    start(erlang, apply, [Fun, []]).

%%% @doc
%%% Starts a task with the given module, function, and arguments.
%%% @end
-spec start(module(), atom(), [term()]) -> {ok, pid()}.
start(Module, Function, Args) when is_atom(Module), is_atom(Function), is_list(Args) ->
    {ok, proc_lib:spawn(Module, Function, Args)}.

%%% @doc
%%% Returns a child specification to start a task under a supervisor.
%%%
%%% `Arg' is either a zero-arity function or a `{Module, Function, Args}'
%%% tuple. The task is started with start_link and is `temporary'.
%%% @end
-spec child_spec(task_fun() | {module(), atom(), [term()]}) -> supervisor:child_spec().
child_spec(Fun) when is_function(Fun, 0) ->
    #{id => task, start => {task, start_link, [Fun]}, restart => temporary};
child_spec({Module, Function, Args}) when is_atom(Module), is_atom(Function), is_list(Args) ->
    #{id => task, start => {task, start_link, [Module, Function, Args]}, restart => temporary}.

%%% @doc
%%% Unlinks and shuts down the task, with a timeout of 5000 ms.
%%% @end
-spec shutdown(task()) -> yield_result().
shutdown(Task) ->
    shutdown(Task, 5000).

%%% @doc
%%% Unlinks and shuts down the task, and then checks for a reply.
%%%
%%% Returns `{ok, Reply}' if the reply was received while shutting down
%%% the task, `{exit, Reason}' if the task raised or died, otherwise `nil'.
%%%
%%% The second argument is either a timeout or `brutal_kill'. With a
%%% timeout, a `shutdown' exit signal is sent to the task and, if it does
%%% not exit within the timeout, it is killed. With `brutal_kill' the task
%%% is killed straight away.
%%% @end
-spec shutdown(task(), timeout() | brutal_kill) -> yield_result().
shutdown(#task{pid = undefined} = Task, _) ->
    ignore(Task);
shutdown(#task{pid = Pid, ref = Ref} = Task, How) ->
    check_owner(Task, shutdown, [Task, How]),
    Mon = monitor(process, Pid),
    unlink(Pid),
    {Signal, Timeout} = case How of
        brutal_kill -> {kill, infinity};
        _ -> {shutdown, How}
    end,
    exit(Pid, Signal),
    shutdown_receive(Task, Ref, Mon, Signal, Timeout).

shutdown_receive(#task{pid = Pid} = Task, Ref, Mon, Signal, Timeout) ->
    receive
        {'DOWN', Mon, process, _, Reason} ->
            demonitor(Ref, [flush]),
            case flush_reply(Ref) of
                nil when Reason =:= shutdown; Reason =:= killed; Reason =:= noproc -> nil;
                nil -> {exit, Reason};
                Result -> Result
            end
    after Timeout ->
        exit(Pid, kill),
        shutdown_receive(Task, Ref, Mon, Signal, infinity)
    end.

%%% @doc
%%% Ignores an existing task.
%%%
%%% The task continues running, but it is unlinked and its reply will be
%%% discarded. Returns `{ok, Reply}' or `{exit, Reason}' if the task had
%%% already completed, `nil' otherwise.
%%% @end
-spec ignore(task()) -> yield_result().
ignore(#task{ref = Ref, pid = Pid} = Task) ->
    check_owner(Task, ignore, [Task]),
    receive
        {Ref, Reply} ->
            Pid =/= undefined andalso unlink(Pid),
            demonitor(Ref, [flush]),
            to_yield_result(Reply);
        {'DOWN', Ref, process, _, Reason} ->
            {exit, Reason}
    after 0 ->
        Pid =/= undefined andalso unlink(Pid),
        demonitor(Ref, [flush]),
        nil
    end.

%%% @doc
%%% Returns a task that is already completed with the given result.
%%%
%%% It can be awaited or yielded like any other task. This is useful for
%%% APIs that work with both synchronous and asynchronous operations.
%%% @end
-spec completed(term()) -> task().
completed(Result) ->
    Ref = make_ref(),
    self() ! {Ref, Result},
    #task{pid = undefined, ref = Ref, owner = self(), mfa = {task, completed, 1}}.

%%%=============================================================================
%%% Internal API used by task_supervisor
%%%=============================================================================

%% @private
%% Body of a task process: waits for the alias to reply to, then runs
%% the function and sends the result.
-spec run_after_ref(pid(), module(), atom(), [term()]) -> term().
run_after_ref(Owner, Module, Function, Args) ->
    put('$callers', [Owner]),
    receive {'$task_ref', Ref} -> Ref ! {Ref, run(Module, Function, Args)} end.

%% @private
%% Turns a process running run_after_ref/4 into a task owned by the
%% caller, optionally linking to it.
-spec attach(pid(), boolean(), mfa()) -> task().
attach(Pid, Link, MFA) ->
    Link andalso link(Pid),
    Ref = monitor(process, Pid, [{alias, demonitor}]),
    Pid ! {'$task_ref', Ref},
    #task{pid = Pid, ref = Ref, owner = self(), mfa = MFA}.

%% @private
%% Eager implementation of async_stream: keeps up to MaxConcurrency tasks
%% running, each with its own deadline. Spawn(M, F, A) starts one task.
-spec stream(list(), module(), atom(), fun((term()) -> [term()]), [stream_option()],
             fun((module(), atom(), [term()]) -> task())) ->
    [{ok, term()} | {exit, term()}].
stream(List, Module, Function, ArgsFun, Opts, Spawn) ->
    Max = proplists:get_value(max_concurrency, Opts, erlang:system_info(schedulers_online)),
    Ordered = proplists:get_value(ordered, Opts, true),
    Timeout = proplists:get_value(timeout, Opts, 5000),
    OnTimeout = proplists:get_value(on_timeout, Opts, exit),
    Zip = proplists:get_value(zip_input_on_exit, Opts, false),
    (is_integer(Max) andalso Max > 0) orelse error({badarg, {max_concurrency, Max}}),
    lists:member(OnTimeout, [exit, kill_task]) orelse error({badarg, {on_timeout, OnTimeout}}),
    Config = #{module => Module, function => Function, args => ArgsFun, max => Max,
               timeout => Timeout, on_timeout => OnTimeout, zip => Zip, spawn => Spawn},
    Pending = lists:zip(lists:seq(1, length(List)), List),
    Results = stream_loop(Pending, #{}, [], Config),
    case Ordered of
        true -> [R || {_, R} <- lists:keysort(1, Results)];
        false -> [R || {_, R} <- lists:reverse(Results)]
    end.

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

%% Spawns a task process linked to the caller and monitored through an
%% alias, then hands it the alias to reply to.
spawn_task(Module, Function, Args) ->
    attach(proc_lib:spawn_link(?MODULE, run_after_ref, [self(), Module, Function, Args]),
           false, {Module, Function, length(Args)}).

run(Module, Function, Args) ->
    try
        apply(Module, Function, Args)
    catch
        Class:Reason:Stacktrace -> {?RAISE, Class, Reason, Stacktrace}
    end.

unwrap({?RAISE, Class, Reason, Stacktrace}) -> erlang:raise(Class, Reason, Stacktrace);
unwrap(Reply) -> Reply.

to_yield_result({?RAISE, _Class, Reason, _Stacktrace}) -> {exit, Reason};
to_yield_result(Reply) -> {ok, Reply}.

flush_reply(Ref) ->
    receive
        {Ref, Reply} -> to_yield_result(Reply)
    after 0 -> nil
    end.

check_owner(#task{owner = Owner}, Fun, Args) ->
    case self() of
        Owner -> ok;
        _ -> error({not_owner, {task, Fun, Args}})
    end.

demonitor_all(Refs) ->
    maps:foreach(fun(Ref, _) -> demonitor(Ref, [flush]) end, Refs).

start_timer(infinity, _TimeoutRef) -> undefined;
start_timer(Timeout, TimeoutRef) -> erlang:send_after(Timeout, self(), TimeoutRef).

cancel_timer(undefined, _TimeoutRef) -> ok;
cancel_timer(TimerRef, TimeoutRef) ->
    erlang:cancel_timer(TimerRef),
    receive TimeoutRef -> ok after 0 -> ok end.

stream_loop([], Running, Acc, _Config) when map_size(Running) =:= 0 ->
    Acc;
stream_loop([{Index, Elem} | Rest], Running, Acc, #{max := Max} = Config)
  when map_size(Running) < Max ->
    #{module := M, function := F, args := ArgsFun, timeout := Timeout, spawn := Spawn} = Config,
    #task{pid = Pid, ref = Ref} = Spawn(M, F, ArgsFun(Elem)),
    Deadline = case Timeout of
        infinity -> infinity;
        _ -> erlang:monotonic_time(millisecond) + Timeout
    end,
    stream_loop(Rest, Running#{Ref => {Index, Elem, Pid, Deadline}}, Acc, Config);
stream_loop(Pending, Running, Acc, Config) ->
    receive
        {Ref, Reply} when is_map_key(Ref, Running) ->
            demonitor(Ref, [flush]),
            {{Index, Elem, _, _}, Running1} = maps:take(Ref, Running),
            Result = stream_result(to_yield_result(Reply), Elem, Config),
            stream_loop(Pending, Running1, [{Index, Result} | Acc], Config);
        {'DOWN', Ref, process, _, Reason} when is_map_key(Ref, Running) ->
            {{Index, Elem, _, _}, Running1} = maps:take(Ref, Running),
            Result = stream_result({exit, Reason}, Elem, Config),
            stream_loop(Pending, Running1, [{Index, Result} | Acc], Config)
    after next_timeout(Running) ->
        case Config of
            #{on_timeout := exit, timeout := Timeout} ->
                maps:foreach(fun(Ref, {_, _, Pid, _}) -> kill_task(Pid, Ref) end, Running),
                exit({timeout, {task, async_stream, [Timeout]}});
            #{on_timeout := kill_task} ->
                Now = erlang:monotonic_time(millisecond),
                Expired = maps:filter(fun(_, {_, _, _, D}) -> D =/= infinity andalso D =< Now end,
                                      Running),
                Killed = maps:fold(
                    fun(Ref, {Index, Elem, Pid, _}, A) ->
                        kill_task(Pid, Ref),
                        [{Index, stream_result({exit, timeout}, Elem, Config)} | A]
                    end, Acc, Expired),
                stream_loop(Pending, maps:without(maps:keys(Expired), Running), Killed, Config)
        end
    end.

next_timeout(Running) ->
    Deadlines = [D || {_, _, _, D} <- maps:values(Running), D =/= infinity],
    case Deadlines of
        [] -> infinity;
        _ -> max(0, lists:min(Deadlines) - erlang:monotonic_time(millisecond))
    end.

kill_task(Pid, Ref) ->
    unlink(Pid),
    exit(Pid, kill),
    demonitor(Ref, [flush]).

stream_result({exit, Reason}, Elem, #{zip := true}) -> {exit, {Elem, Reason}};
stream_result(Result, _Elem, _Config) -> Result.
