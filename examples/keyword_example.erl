%%% @doc
%%% Example usage of the keyword module.
%%% This demonstrates common patterns for working with keyword lists.
%%% @end
-module(keyword_example).

-export([configuration_example/0, options_parsing_example/0,
         data_manipulation_example/0, merge_example/0]).

%%% @doc
%%% Demonstrates using keyword lists for configuration management.
%%% @end
-spec configuration_example() -> ok.
configuration_example() ->
    io:format("=== Configuration Management Example ===~n"),

    % Start with default configuration
    DefaultConfig = [
        {host, "localhost"},
        {port, 8080},
        {ssl, false},
        {timeout, 5000},
        {pool_size, 5}
    ],

    io:format("Default config: ~p~n", [DefaultConfig]),

    % Override some settings
    UserConfig = [
        {port, 3000},
        {ssl, true},
        {cert_file, "/path/to/cert.pem"}
    ],

    % Merge configurations (user settings take precedence)
    FinalConfig = keyword:merge(DefaultConfig, UserConfig),
    io:format("Final config: ~p~n", [FinalConfig]),

    % Extract specific settings
    ServerHost = keyword:get(FinalConfig, host, "0.0.0.0"),
    ServerPort = keyword:get(FinalConfig, port, 8080),
    UseSsl = keyword:get(FinalConfig, ssl, false),

    io:format("Server will run on ~s:~p (SSL: ~p)~n", [ServerHost, ServerPort, UseSsl]),

    % Check if optional settings are present
    case keyword:has_key(FinalConfig, cert_file) of
        true ->
            CertFile = keyword:get(FinalConfig, cert_file),
            io:format("SSL certificate: ~s~n", [CertFile]);
        false ->
            io:format("No SSL certificate configured~n")
    end,

    ok.

%%% @doc
%%% Demonstrates parsing and validating options.
%%% @end
-spec options_parsing_example() -> ok.
options_parsing_example() ->
    io:format("=== Options Parsing Example ===~n"),

    % Simulate command line options
    RawOptions = [
        {verbose, true},
        {output, "/tmp/result.txt"},
        {format, json},
        {workers, 4},
        {timeout, 30000}
    ],

    io:format("Raw options: ~p~n", [RawOptions]),

    % Validate and extract required options
    RequiredKeys = [output, format],
    {RequiredOpts, OptionalOpts} = keyword:split(RawOptions, RequiredKeys),

    io:format("Required options: ~p~n", [RequiredOpts]),
    io:format("Optional options: ~p~n", [OptionalOpts]),

    % Validate required options are present
    case validate_required_options(RequiredOpts, RequiredKeys) of
        ok ->
            io:format("All required options present~n"),

            % Extract and process options
            OutputFile = keyword:get(RequiredOpts, output),
            Format = keyword:get(RequiredOpts, format),
            Verbose = keyword:get(OptionalOpts, verbose, false),
            Workers = keyword:get(OptionalOpts, workers, 1),

            io:format("Processing with:~n"),
            io:format("  Output: ~s~n", [OutputFile]),
            io:format("  Format: ~p~n", [Format]),
            io:format("  Verbose: ~p~n", [Verbose]),
            io:format("  Workers: ~p~n", [Workers]);
        {missing, Missing} ->
            io:format("Missing required options: ~p~n", [Missing])
    end,

    ok.

%%% @doc
%%% Demonstrates data manipulation with keyword lists.
%%% @end
-spec data_manipulation_example() -> ok.
data_manipulation_example() ->
    io:format("=== Data Manipulation Example ===~n"),

    % Start with some user preferences
    UserPrefs = [
        {theme, dark},
        {language, en},
        {notifications, true},
        {auto_save, true},
        {font_size, 14}
    ],

    io:format("Original preferences: ~p~n", [UserPrefs]),

    % Update theme preference
    UpdatedPrefs1 = keyword:replace(UserPrefs, theme, light),
    io:format("After theme change: ~p~n", [UpdatedPrefs1]),

    % Add new preference if not exists
    UpdatedPrefs2 = keyword:put_new(UpdatedPrefs1, sidebar_width, 250),
    UpdatedPrefs3 = keyword:put_new(UpdatedPrefs2, theme, dark), % Should not change
    io:format("After adding sidebar_width: ~p~n", [UpdatedPrefs3]),

    % Remove some preferences
    CleanPrefs = keyword:drop(UpdatedPrefs3, [auto_save, font_size]),
    io:format("After removing auto_save and font_size: ~p~n", [CleanPrefs]),

    % Get all preference keys and values
    AllKeys = keyword:keys(CleanPrefs),
    AllValues = keyword:values(CleanPrefs),
    io:format("All keys: ~p~n", [AllKeys]),
    io:format("All values: ~p~n", [AllValues]),

    % Pop a preference
    {ThemeValue, RemainingPrefs} = keyword:pop(CleanPrefs, theme, default),
    io:format("Popped theme (~p), remaining: ~p~n", [ThemeValue, RemainingPrefs]),

    ok.

%%% @doc
%%% Demonstrates merging and combining keyword lists.
%%% @end
-spec merge_example() -> ok.
merge_example() ->
    io:format("=== Merge Example ===~n"),

    % Database configuration
    DbConfig = [
        {driver, mysql},
        {host, "db.example.com"},
        {port, 3306},
        {database, "myapp"},
        {pool_size, 10}
    ],

    % Cache configuration
    CacheConfig = [
        {driver, redis},
        {host, "cache.example.com"},
        {port, 6379},
        {ttl, 3600}
    ],

    % Environment-specific overrides
    ProductionOverrides = [
        {host, "prod-db.example.com"},  % Override DB host
        {pool_size, 20},                % Override DB pool size
        {ssl, true},                    % Add SSL requirement
        {backup_host, "backup-db.example.com"} % Add backup host
    ],

    io:format("Database config: ~p~n", [DbConfig]),
    io:format("Cache config: ~p~n", [CacheConfig]),
    io:format("Production overrides: ~p~n", [ProductionOverrides]),

    % Apply production overrides to database config
    ProductionDbConfig = keyword:merge(DbConfig, ProductionOverrides),
    io:format("Production DB config: ~p~n", [ProductionDbConfig]),

    % Create complete application config
    AppConfig = [
        {db, ProductionDbConfig},
        {cache, CacheConfig},
        {log_level, info},
        {environment, production}
    ],

    io:format("Complete app config: ~p~n", [AppConfig]),

    % Extract and display final settings
    DbSettings = keyword:get(AppConfig, db),
    DbHost = keyword:get(DbSettings, host),
    DbPort = keyword:get(DbSettings, port),
    DbPoolSize = keyword:get(DbSettings, pool_size),

    io:format("Final database settings:~n"),
    io:format("  Host: ~s~n", [DbHost]),
    io:format("  Port: ~p~n", [DbPort]),
    io:format("  Pool size: ~p~n", [DbPoolSize]),
    io:format("  SSL enabled: ~p~n", [keyword:has_key(DbSettings, ssl)]),

    ok.

%%%=============================================================================
%%% Helper functions
%%%=============================================================================

validate_required_options(Options, RequiredKeys) ->
    ProvidedKeys = keyword:keys(Options),
    ProvidedKeySet = sets:from_list(ProvidedKeys),
    RequiredKeySet = sets:from_list(RequiredKeys),

    case sets:is_subset(RequiredKeySet, ProvidedKeySet) of
        true -> ok;
        false ->
            Missing = sets:to_list(sets:subtract(RequiredKeySet, ProvidedKeySet)),
            {missing, Missing}
    end.