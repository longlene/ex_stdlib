%%% @doc
%%% Example usage of the process module.
%%% This demonstrates common patterns for process management and utilities.
%%% @end
-module(process_example).

-export([basic_example/0, monitoring_example/0, timer_example/0,
         registration_example/0, dictionary_example/0]).

%%% @doc
%%% Demonstrates basic process utilities.
%%% @end
-spec basic_example() -> ok.
basic_example() ->
    io:format("=== Basic Process Example ===~n"),

    % Check if current process is alive
    io:format("Current process alive: ~p~n", [process:alive(self())]),

    % Spawn a worker process
    Worker = spawn(fun() ->
        io:format("Worker process ~p started~n", [self()]),
        timer:sleep(1000),
        io:format("Worker process ~p finishing~n", [self()])
    end),

    % Check worker is alive
    io:format("Worker ~p alive: ~p~n", [Worker, process:alive(Worker)]),

    % Get process info
    case process:info(Worker, status) of
        {status, Status} ->
            io:format("Worker status: ~p~n", [Status]);
        undefined ->
            io:format("Worker already terminated~n")
    end,

    % Wait for worker to finish
    timer:sleep(1200),
    io:format("Worker ~p alive after sleep: ~p~n", [Worker, process:alive(Worker)]),

    ok.

%%% @doc
%%% Demonstrates process monitoring.
%%% @end
-spec monitoring_example() -> ok.
monitoring_example() ->
    io:format("=== Process Monitoring Example ===~n"),

    % Set trap_exit to handle monitor messages
    OldTrapExit = process:flag(trap_exit, true),

    % Spawn a process that will exit
    Worker = spawn_link(fun() ->
        io:format("Monitored worker ~p started~n", [self()]),
        timer:sleep(500),
        exit(normal)
    end),

    % Monitor the process
    MonitorRef = process:monitor(Worker),
    io:format("Monitoring worker ~p with ref ~p~n", [Worker, MonitorRef]),

    % Wait for DOWN message
    receive
        {'DOWN', MonitorRef, process, Worker, Reason} ->
            io:format("Worker ~p terminated with reason: ~p~n", [Worker, Reason]);
        {'EXIT', Worker, Reason} ->
            io:format("Worker ~p exited with reason: ~p~n", [Worker, Reason])
    after 1000 ->
        io:format("No monitor message received~n")
    end,

    % Restore original trap_exit setting
    process:flag(trap_exit, OldTrapExit),
    ok.

%%% @doc
%%% Demonstrates timer functions.
%%% @end
-spec timer_example() -> ok.
timer_example() ->
    io:format("=== Timer Example ===~n"),

    % Send a delayed message
    TimerRef = process:send_after(500, self(), delayed_message),
    io:format("Scheduled delayed message with ref: ~p~n", [TimerRef]),

    % Send periodic messages
    {ok, IntervalRef} = process:send_interval(200, self(), periodic_message),
    io:format("Scheduled periodic messages with ref: ~p~n", [IntervalRef]),

    % Collect some messages
    collect_messages(0, 3),

    % Cancel the interval timer
    timer:cancel(IntervalRef),
    io:format("Cancelled periodic timer~n"),

    % Clean up any remaining messages
    timer:sleep(300),
    flush_messages(),

    ok.

%%% @doc
%%% Demonstrates process registration.
%%% @end
-spec registration_example() -> ok.
registration_example() ->
    io:format("=== Registration Example ===~n"),

    % Register current process
    process:register(example_worker, self()),
    io:format("Registered current process as 'example_worker'~n"),

    % Check registration
    case process:whereis(example_worker) of
        undefined ->
            io:format("Process not found~n");
        Pid ->
            io:format("Found process ~p registered as 'example_worker'~n", [Pid])
    end,

    % List all registered processes
    Registered = process:registered(),
    io:format("All registered processes: ~p~n", [Registered]),

    % Send a message using the registered name
    spawn(fun() ->
        timer:sleep(100),
        example_worker ! {greeting, "Hello from spawned process!"}
    end),

    % Receive the message
    receive
        {greeting, Msg} ->
            io:format("Received: ~s~n", [Msg])
    after 500 ->
        io:format("No greeting received~n")
    end,

    % Unregister
    process:unregister(example_worker),
    io:format("Unregistered 'example_worker'~n"),

    ok.

%%% @doc
%%% Demonstrates process dictionary usage.
%%% @end
-spec dictionary_example() -> ok.
dictionary_example() ->
    io:format("=== Process Dictionary Example ===~n"),

    % Store some values
    process:put(user_id, 12345),
    process:put(session_token, "abc123xyz"),
    process:put(preferences, #{theme => dark, language => en}),

    io:format("Stored values in process dictionary~n"),

    % Retrieve specific values
    UserId = process:get(user_id),
    Token = process:get(session_token),
    Prefs = process:get(preferences),

    io:format("User ID: ~p~n", [UserId]),
    io:format("Session Token: ~p~n", [Token]),
    io:format("Preferences: ~p~n", [Prefs]),

    % Get all keys
    Keys = process:get_keys(),
    io:format("All keys: ~p~n", [Keys]),

    % Get keys for a specific value
    UserIdKeys = process:get_keys(12345),
    io:format("Keys with value 12345: ~p~n", [UserIdKeys]),

    % Get entire dictionary
    Dict = process:get(),
    io:format("Complete dictionary: ~p~n", [Dict]),

    % Remove specific key
    OldToken = process:erase(session_token),
    io:format("Removed session_token, old value: ~p~n", [OldToken]),

    % Check what's left
    RemainingKeys = process:get_keys(),
    io:format("Remaining keys: ~p~n", [RemainingKeys]),

    % Clear everything
    OldDict = process:erase(),
    io:format("Cleared dictionary, old contents: ~p~n", [OldDict]),

    ok.

%%%=============================================================================
%%% Helper functions
%%%=============================================================================

collect_messages(Count, Max) when Count >= Max ->
    io:format("Collected ~p messages~n", [Count]);
collect_messages(Count, Max) ->
    receive
        delayed_message ->
            io:format("Received delayed message (~p/~p)~n", [Count + 1, Max]),
            collect_messages(Count + 1, Max);
        periodic_message ->
            io:format("Received periodic message (~p/~p)~n", [Count + 1, Max]),
            collect_messages(Count + 1, Max)
    after 1000 ->
        io:format("Timeout waiting for messages, collected ~p~n", [Count])
    end.

flush_messages() ->
    receive
        Msg ->
            io:format("Flushed message: ~p~n", [Msg]),
            flush_messages()
    after 0 ->
        ok
    end.