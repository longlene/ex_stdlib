%%% @doc
%%% Example usage of the registry module.
%%% This demonstrates common patterns for process registration and discovery.
%%% @end
-module(registry_example).

-export([start_registry/0, pubsub_example/0, service_discovery_example/0]).

%%% @doc
%%% Starts a basic registry and demonstrates simple key-value registration.
%%% @end
-spec start_registry() -> ok.
start_registry() ->
    % Start a unique registry
    {ok, _} = registry:start_link([{keys, unique}, {name, my_registry}]),

    % Register current process with a key
    {ok, _} = registry:register(my_registry, "service1", {erlang, node}),

    % Lookup the registration
    Result = registry:lookup(my_registry, "service1"),
    io:format("Lookup result: ~p~n", [Result]),

    % Update the value
    {NewValue, OldValue} = registry:update_value(my_registry, "service1",
                                                 fun({M, F}) -> {M, F, []} end),
    io:format("Updated value from ~p to ~p~n", [OldValue, NewValue]),

    % Clean up
    registry:unregister(my_registry, "service1"),
    exit(whereis(my_registry), shutdown),
    ok.

%%% @doc
%%% Demonstrates using registry for a simple publish-subscribe system.
%%% @end
-spec pubsub_example() -> ok.
pubsub_example() ->
    % Start a duplicate registry for pubsub
    {ok, _} = registry:start_link([{keys, duplicate}, {name, pubsub_registry}]),

    % Start some subscriber processes
    Parent = self(),
    Subscriber1 = spawn(fun() ->
        registry:register(pubsub_registry, "news", subscriber1),
        io:format("Subscriber1 registered~n"),
        receive
            {broadcast, Message} ->
                io:format("Subscriber1 received: ~p~n", [Message]),
                Parent ! {received, subscriber1}
        end
    end),

    Subscriber2 = spawn(fun() ->
        registry:register(pubsub_registry, "news", subscriber2),
        io:format("Subscriber2 registered~n"),
        receive
            {broadcast, Message} ->
                io:format("Subscriber2 received: ~p~n", [Message]),
                Parent ! {received, subscriber2}
        end
    end),

    % Wait a bit for registrations
    timer:sleep(50),

    % Publish a message to all subscribers
    Message = "Breaking news: Registry is working!",
    io:format("Publishing message: ~p~n", [Message]),

    registry:dispatch(pubsub_registry, "news", fun(Entries) ->
        [Pid ! {broadcast, Message} || {Pid, _Value} <- Entries]
    end),

    % Wait for confirmations
    receive {received, subscriber1} -> ok end,
    receive {received, subscriber2} -> ok end,

    io:format("All subscribers received the message~n"),

    % Clean up
    exit(whereis(pubsub_registry), shutdown),
    ok.

%%% @doc
%%% Demonstrates using registry for service discovery.
%%% @end
-spec service_discovery_example() -> ok.
service_discovery_example() ->
    % Start a duplicate registry for services
    {ok, _} = registry:start_link([{keys, duplicate}, {name, service_registry}]),

    % Register multiple services
    spawn(fun() ->
        registry:register(service_registry, "database", {mysql, "localhost", 3306}),
        timer:sleep(200)  % Keep process alive
    end),

    spawn(fun() ->
        registry:register(service_registry, "database", {postgres, "localhost", 5432}),
        timer:sleep(200)  % Keep process alive
    end),

    spawn(fun() ->
        registry:register(service_registry, "cache", {redis, "localhost", 6379}),
        timer:sleep(200)  % Keep process alive
    end),

    timer:sleep(50), % Wait for registrations

    % Discover all database services
    DatabaseServices = registry:lookup(service_registry, "database"),
    io:format("Available database services: ~p~n", [DatabaseServices]),

    % Discover cache services
    CacheServices = registry:lookup(service_registry, "cache"),
    io:format("Available cache services: ~p~n", [CacheServices]),

    % Use registry for load balancing - pick first available service
    case DatabaseServices of
        [] ->
            io:format("No database services available~n");
        [{_Pid, ServiceInfo} | _] ->
            io:format("Using database service: ~p~n", [ServiceInfo])
    end,

    % Clean up
    exit(whereis(service_registry), shutdown),
    ok.