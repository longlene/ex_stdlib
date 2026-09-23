%%% @doc
%%% A local, decentralized and scalable key-value process storage.
%%%
%%% It allows developers to lookup one or more processes with a given key.
%%% If the registry has unique keys, a key points to 0 or 1 process.
%%% If the registry allows duplicate keys, a single key may point to any
%%% number of processes. In both cases, different keys could identify the
%%% same process.
%%%
%%% Each entry in the registry is associated to the process that has
%%% registered the key. If the process crashes, the keys associated to that
%%% process are automatically removed. All key comparisons in the registry
%%% are done using the match operation (=:=).
%%%
%%% The registry can be used for different purposes, such as name lookups (using
%%% the via option), storing properties, custom dispatching rules, or a pubsub
%%% implementation.
%%%
%%% == Using in via ==
%%%
%%% Once the registry is started with a given name using
%%% start_link/1, it can be used to register and access named
%%% processes using the {via, registry, {registry_name, key}} tuple,
%%% or {via, registry, {registry_name, key, value}} to also store a value:
%%%
%%% ```
%%% {ok, _} = registry:start_link([{keys, unique}, {name, my_registry}]),
%%% Name = {via, registry, {my_registry, "agent"}},
%%% {ok, _} = agent:start_link(fun() -> 0 end, [{name, Name}]),
%%% 0 = agent:get(Name, fun(State) -> State end).
%%% '''
%%%
%%% == Using as a dispatcher ==
%%%
%%% Registry has a dispatch mechanism that allows developers to implement custom
%%% dispatch logic triggered from the caller. For example:
%%%
%%% ```
%%% {ok, _} = registry:start_link([{keys, duplicate}, {name, dispatcher_test}]),
%%% {ok, _} = registry:register(dispatcher_test, "hello", {io, format}),
%%% registry:dispatch(dispatcher_test, "hello", fun(Entries) ->
%%%     [apply(M, F, [Pid, "Hello ~p~n"]) || {Pid, {M, F}} <- Entries]
%%% end).
%%% '''
%%%
%%% @end
-module(registry).

%% API
-export([start_link/1]).
-export([register/3, unregister/2]).
-export([lookup/2, keys/2, values/3]).
-export([dispatch/3, dispatch/4]).
-export([update_value/3]).
-export([register_name/2, unregister_name/1, whereis_name/1, send/2]).
-export([via_register/3, via_unregister/3, via_whereis/2, via_send/4]).
-deprecated([{via_register, 3, "use {via, registry, Name} or register_name/2"},
             {via_unregister, 3, "use unregister_name/1"},
             {via_whereis, 2, "use whereis_name/1"},
             {via_send, 4, "use send/2"}]).

%% gen_server callbacks
-behaviour(gen_server).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3]).

%% Types
-type keys() :: unique | duplicate.
-type key() :: term().
-type value() :: term().
-type registry() :: atom().
-type entry() :: {pid(), value()}.
-type dispatcher() :: fun(([entry()]) -> term()).

-type via_name() :: {registry(), key()} | {registry(), key(), value()}.

-export_type([keys/0, key/0, value/0, registry/0, entry/0, via_name/0]).

-record(state, {
    keys :: keys(),
    key_table :: ets:tid(),
    pid_table :: ets:tid(),
    monitors = #{} :: #{pid() => reference()}
}).

%%% @doc
%%% Starts a registry with the given options.
%%%
%%% The supported options are:
%%%
%%% - {keys, Keys} - either unique or duplicate. Defaults to unique.
%%% - {name, Name} - the name of the registry. Required.
%%%
%%% If keys is unique, a key can only be registered by one process.
%%% If keys is duplicate, multiple processes can register under the same key.
%%%
%%% Returns {ok, Pid} on success.
%%% @end
-spec start_link([{keys, keys()} | {name, atom()}]) -> {ok, pid()} | {error, term()}.
start_link(Options) ->
    Name = proplists:get_value(name, Options),
    case Name of
        undefined ->
            {error, {badarg, "name option is required"}};
        _ ->
            gen_server:start_link({local, Name}, ?MODULE, Options, [])
    end.

%%% @doc
%%% Registers the current process under the given key with an associated value.
%%%
%%% Returns {ok, Owner} on success where Owner is the registry process PID.
%%% Returns {error, {already_registered, Pid}} if the key is already taken
%%% in a unique registry.
%%% @end
-spec register(registry(), key(), value()) -> {ok, pid()} | {error, term()}.
register(Registry, Key, Value) ->
    gen_server:call(Registry, {register, self(), Key, Value}).

%%% @doc
%%% Unregisters the current process from the given key.
%%%
%%% Always returns ok.
%%% @end
-spec unregister(registry(), key()) -> ok.
unregister(Registry, Key) ->
    gen_server:call(Registry, {unregister, self(), Key}).

%%% @doc
%%% Looks up processes registered under the given key.
%%%
%%% Returns a list of {Pid, Value} tuples. For unique registries,
%%% the list will have at most one element.
%%% @end
-spec lookup(registry(), key()) -> [entry()].
lookup(Registry, Key) ->
    try
        gen_server:call(Registry, {lookup, Key})
    catch
        exit:{noproc, _} -> []
    end.

%%% @doc
%%% Returns all keys registered by the given process.
%%% @end
-spec keys(registry(), pid()) -> [key()].
keys(Registry, Pid) ->
    try
        gen_server:call(Registry, {keys, Pid})
    catch
        exit:{noproc, _} -> []
    end.

%%% @doc
%%% Returns the values registered by the given process under the given key.
%%%
%%% For unique registries, returns a list with at most one element.
%%% For duplicate registries, returns a list with zero or more elements.
%%% @end
-spec values(registry(), key(), pid()) -> [value()].
values(Registry, Key, Pid) ->
    try
        gen_server:call(Registry, {values, Key, Pid})
    catch
        exit:{noproc, _} -> []
    end.

%%% @doc
%%% Invokes the callback with all entries under the given key.
%%%
%%% The callback receives a list of {Pid, Value} tuples. If there are
%%% no entries for the given key, the callback is not invoked.
%%% @end
-spec dispatch(registry(), key(), dispatcher()) -> ok.
dispatch(Registry, Key, Callback) ->
    dispatch(Registry, Key, Callback, []).

-spec dispatch(registry(), key(), dispatcher(), list()) -> ok.
dispatch(Registry, Key, Callback, _Options) ->
    case lookup(Registry, Key) of
        [] ->
            ok;
        Entries ->
            Callback(Entries),
            ok
    end.

%%% @doc
%%% Updates the value for the given key for the current process.
%%%
%%% Returns {NewValue, OldValue} on success or error if there is no
%%% such key registered by the current process.
%%%
%%% Only works with unique registries.
%%% @end
-spec update_value(registry(), key(), fun((value()) -> value())) ->
    {value(), value()} | error.
update_value(Registry, Key, Callback) ->
    gen_server:call(Registry, {update_value, self(), Key, Callback}).

%%% @doc
%%% Registers `Pid' under a `{Registry, Key}' or `{Registry, Key, Value}' name.
%%%
%%% This is the `{via, registry, Name}' callback used by OTP behaviours
%%% (gen_server, gen_statem, supervisor...). The value defaults to `nil'.
%%% Only unique registries are supported.
%%% @end
-spec register_name(via_name(), pid()) -> yes | no.
register_name({Registry, Key}, Pid) ->
    register_name({Registry, Key, nil}, Pid);
register_name({Registry, Key, Value}, Pid) when is_pid(Pid) ->
    case gen_server:call(Registry, {register, Pid, Key, Value}) of
        {ok, _} -> yes;
        {error, _} -> no
    end.

%%% @doc
%%% Unregisters a `{via, registry, Name}' name.
%%% @end
-spec unregister_name(via_name()) -> ok.
unregister_name({Registry, Key}) ->
    unregister_name({Registry, Key, nil});
unregister_name({Registry, Key, _Value}) ->
    case whereis_name({Registry, Key}) of
        undefined -> ok;
        Pid -> gen_server:call(Registry, {unregister, Pid, Key})
    end.

%%% @doc
%%% Returns the process registered under a `{via, registry, Name}' name,
%%% or `undefined'.
%%% @end
-spec whereis_name(via_name()) -> pid() | undefined.
whereis_name({Registry, Key}) ->
    case lookup(Registry, Key) of
        [{Pid, _}] -> Pid;
        _ -> undefined
    end;
whereis_name({Registry, Key, _Value}) ->
    whereis_name({Registry, Key}).

%%% @doc
%%% Sends `Msg' to the process registered under a `{via, registry, Name}'
%%% name. Exits with `{badarg, {Name, Msg}}' if no process is registered.
%%% @end
-spec send(via_name(), term()) -> pid().
send(Name, Msg) ->
    case whereis_name(Name) of
        undefined ->
            exit({badarg, {Name, Msg}});
        Pid ->
            Pid ! Msg,
            Pid
    end.

%%% @doc
%%% Deprecated: use `{via, registry, Name}' or register_name/2.
%%% @end
-spec via_register(atom(), term(), pid()) -> yes | no.
via_register(RegistryName, {Key, Value}, Pid) ->
    register_name({RegistryName, Key, Value}, Pid);
via_register(RegistryName, Key, Pid) ->
    register_name({RegistryName, Key}, Pid).

%%% @doc
%%% Deprecated: use unregister_name/1.
%%% @end
-spec via_unregister(atom(), term(), pid()) -> ok.
via_unregister(RegistryName, {Key, _Value}, _Pid) ->
    unregister(RegistryName, Key);
via_unregister(RegistryName, Key, _Pid) ->
    unregister(RegistryName, Key).

%%% @doc
%%% Deprecated: use whereis_name/1.
%%% @end
-spec via_whereis(atom(), term()) -> pid() | undefined.
via_whereis(RegistryName, {Key, _Value}) ->
    via_whereis(RegistryName, Key);
via_whereis(RegistryName, Key) ->
    case lookup(RegistryName, Key) of
        [{Pid, _}] -> Pid;
        _ -> undefined
    end.

%%% @doc
%%% Deprecated: use send/2.
%%% @end
-spec via_send(atom(), term(), term(), term()) -> pid().
via_send(RegistryName, Name, Msg, _SendOpts) ->
    case via_whereis(RegistryName, Name) of
        undefined ->
            exit({badarg, {RegistryName, Name}});
        Pid ->
            Pid ! Msg,
            Pid
    end.

%%%=============================================================================
%%% gen_server callbacks
%%%=============================================================================

%%% @private
init(Options) ->
    Keys = proplists:get_value(keys, Options, unique),

    case Keys of
        unique -> ok;
        duplicate -> ok;
        _ -> error({badarg, "keys must be unique or duplicate"})
    end,

    % Create ETS tables for key->pid and pid->keys mappings
    KeyTable = ets:new(registry_keys, [
        case Keys of unique -> set; duplicate -> duplicate_bag end,
        protected,
        {read_concurrency, true}
    ]),

    PidTable = ets:new(registry_pids, [
        duplicate_bag,
        protected,
        {read_concurrency, true}
    ]),

    {ok, #state{
        keys = Keys,
        key_table = KeyTable,
        pid_table = PidTable
    }}.

%%% @private
handle_call({register, Pid, Key, Value}, _From, State) ->
    #state{keys = Keys, key_table = KeyTable, pid_table = PidTable} = State,

    case Keys of
        unique ->
            case ets:lookup(KeyTable, Key) of
                [] ->
                    % Key not taken, register it
                    ets:insert(KeyTable, {Key, {Pid, Value}}),
                    ets:insert(PidTable, {Pid, Key}),
                    {reply, {ok, self()}, ensure_monitor(Pid, State)};
                [{Key, {ExistingPid, _}}] ->
                    {reply, {error, {already_registered, ExistingPid}}, State}
            end;
        duplicate ->
            % Always allow registration in duplicate mode
            ets:insert(KeyTable, {Key, {Pid, Value}}),
            ets:insert(PidTable, {Pid, Key}),
            {reply, {ok, self()}, ensure_monitor(Pid, State)}
    end;

handle_call({unregister, Pid, Key}, _From, State) ->
    #state{key_table = KeyTable, pid_table = PidTable} = State,

    % Remove from both tables
    ets:match_delete(KeyTable, {Key, {Pid, '_'}}),
    ets:delete_object(PidTable, {Pid, Key}),

    % Check if this process has any more keys, if not, demonitor
    case ets:member(PidTable, Pid) of
        false -> {reply, ok, demonitor_process(Pid, State)};
        true -> {reply, ok, State}
    end;

handle_call({lookup, Key}, _From, State) ->
    #state{key_table = KeyTable} = State,
    Entries = ets:lookup(KeyTable, Key),
    Result = [{Pid, Value} || {_Key, {Pid, Value}} <- Entries],
    {reply, Result, State};

handle_call({keys, Pid}, _From, State) ->
    #state{pid_table = PidTable} = State,
    Keys = [Key || {_Pid, Key} <- ets:lookup(PidTable, Pid)],
    {reply, Keys, State};

handle_call({values, Key, Pid}, _From, State) ->
    #state{key_table = KeyTable} = State,
    Entries = ets:lookup(KeyTable, Key),
    Values = [Value || {_Key, {P, Value}} <- Entries, P =:= Pid],
    {reply, Values, State};

handle_call({update_value, Pid, Key, Callback}, _From, State) ->
    #state{keys = Keys, key_table = KeyTable} = State,

    case Keys of
        unique ->
            case ets:lookup(KeyTable, Key) of
                [{Key, {Pid, OldValue}}] ->
                    NewValue = Callback(OldValue),
                    ets:insert(KeyTable, {Key, {Pid, NewValue}}),
                    {reply, {NewValue, OldValue}, State};
                _ ->
                    {reply, error, State}
            end;
        duplicate ->
            {reply, {error, "update_value not supported for duplicate registries"}, State}
    end.

%%% @private
handle_cast(_Msg, State) ->
    {noreply, State}.

%%% @private
handle_info({'DOWN', _MonitorRef, process, Pid, _Reason}, State) ->
    #state{key_table = KeyTable, pid_table = PidTable} = State,

    % Get all keys for this process
    Keys = [Key || {_Pid, Key} <- ets:lookup(PidTable, Pid)],

    % Remove all entries for this process
    [ets:match_delete(KeyTable, {Key, {Pid, '_'}}) || Key <- Keys],
    ets:delete(PidTable, Pid),

    {noreply, State#state{monitors = maps:remove(Pid, State#state.monitors)}};

handle_info(_Info, State) ->
    {noreply, State}.

%%% @private
terminate(_Reason, #state{key_table = KeyTable, pid_table = PidTable}) ->
    ets:delete(KeyTable),
    ets:delete(PidTable),
    ok.

%%% @private
code_change(_OldVsn, State, _Extra) ->
    {ok, State}.

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

%% @private
ensure_monitor(Pid, #state{monitors = Monitors} = State) ->
    case Monitors of
        #{Pid := _} -> State;
        _ -> State#state{monitors = Monitors#{Pid => monitor(process, Pid)}}
    end.

%% @private
demonitor_process(Pid, #state{monitors = Monitors} = State) ->
    case maps:take(Pid, Monitors) of
        {Ref, Rest} ->
            demonitor(Ref, [flush]),
            State#state{monitors = Rest};
        error ->
            State
    end.
