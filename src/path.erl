%%% @doc
%%% Path manipulation.
%%%
%%% This module provides functions for manipulating file system paths,
%%% inspired by Elixir's Path module. Paths may be given as strings or
%%% binaries; like the `filename' module, functions return the same type
%%% they were given (a binary for a binary path, a string otherwise).
%%%
%%% Examples:
%%% ```
%%% <<"/foo/baz">> = path:expand(<<"/foo/bar/../baz">>),
%%% "path/to/file" = path:join(["path", "to", "file"]),
%%% "file.txt" = path:basename("/path/to/file.txt"),
%%% {ok, "a/c"} = path:safe_join("a", "b/../c").
%%% '''
%%%
%%% Functions that expand `.' and `..' (expand/1, relative_to/2...) do
%%% not touch the file system, so they assume there are no symlinks
%%% between the paths. Use safe_relative/2 when the path comes from an
%%% untrusted source.
%%% @end
-module(path).

%% API
-export([absname/1, absname/2]).
-export([basename/1, basename/2, dirname/1]).
-export([extname/1, rootname/1, rootname/2]).
-export([join/1, join/2, split/1]).
-export([relative/1, relative_to/2, relative_to/3, relative_to_cwd/1, relative_to_cwd/2]).
-export([safe_relative/1, safe_relative/2, safe_join/2]).
-export([expand/1, expand/2]).
-export([type/1, wildcard/1, wildcard/2]).

%% Types
-type path() :: string() | binary().
-type path_type() :: absolute | relative | volumerelative.
-type relative_to_opt() :: force | {force, boolean()}.

-export_type([path/0, path_type/0, relative_to_opt/0]).

%%% @doc
%%% Converts the given path to an absolute one, relative to the current
%%% working directory. Unlike expand/1, `.' and `..' are not expanded.
%%% @end
-spec absname(path()) -> path().
absname(Path) ->
    filename:absname(Path).

%%% @doc
%%% Converts the given path to an absolute one, relative to `Dir'.
%%% @end
-spec absname(path(), path()) -> path().
absname(Path, Dir) ->
    as(Path, filename:absname(Path, Dir)).

%%% @doc
%%% Returns the last component of the path.
%%% @end
-spec basename(path()) -> path().
basename(Path) ->
    filename:basename(Path).

%%% @doc
%%% Returns the last component of the path with the given extension removed.
%%% @end
-spec basename(path(), path()) -> path().
basename(Path, Ext) ->
    as(Path, filename:basename(Path, Ext)).

%%% @doc
%%% Returns the directory part of the given path.
%%% @end
-spec dirname(path()) -> path().
dirname(Path) ->
    filename:dirname(Path).

%%% @doc
%%% Returns the extension of the last component of the path, including
%%% the dot, or an empty path if there is none.
%%% @end
-spec extname(path()) -> path().
extname(Path) ->
    filename:extension(Path).

%%% @doc
%%% Returns the path with the extension removed.
%%% @end
-spec rootname(path()) -> path().
rootname(Path) ->
    filename:rootname(Path).

%%% @doc
%%% Returns the path with the given extension removed, if it matches.
%%% @end
-spec rootname(path(), path()) -> path().
rootname(Path, Ext) ->
    as(Path, filename:rootname(Path, Ext)).

%%% @doc
%%% Joins a list of paths.
%%%
%%% Like Elixir (and unlike `filename:join/1'), an absolute path on the
%%% right does not discard what is on its left:
%%% `path:join(["a", "/b"])' is `"a/b"'. The result is a binary if the
%%% first element is a binary.
%%% @end
-spec join([path()]) -> path().
join([]) ->
    "";
join([Path]) ->
    Path;
join([First, Second | Rest]) ->
    join([join(First, Second) | Rest]).

%%% @doc
%%% Joins two paths. See join/1.
%%% @end
-spec join(path(), path()) -> path().
join(Left, Right) ->
    case {to_binary(Left), strip_root(to_binary(Right))} of
        {L, <<>>} -> as(Left, remove_trailing_sep(L));
        {<<>>, Rel} -> as(Left, Rel);
        {L, Rel} -> as(Left, filename:join(L, Rel))
    end.

%%% @doc
%%% Splits a path into its components. An empty path returns `[]'.
%%% @end
-spec split(path()) -> [path()].
split(Path) ->
    filename:split(Path).

%%% @doc
%%% Forces the path to be relative by removing its root.
%%%
%%% `path:relative("/usr/local/bin")' is `"usr/local/bin"'.
%%% @end
-spec relative(path()) -> path().
relative(Path) ->
    case filename:split(Path) of
        [] -> Path;
        [Root | Rest] ->
            case filename:pathtype(Root) of
                relative -> Path;
                _ when Rest =:= [] -> as(Path, <<".">>);
                _ -> as(Path, filename:join(Rest))
            end
    end.

%%% @doc
%%% Returns the direct relative path from `Path' in relation to `Cwd'.
%%%
%%% `.' and `..' are expanded. If both paths are absolute, a relative
%%% path is returned when `Path' is under `Cwd', otherwise `Path' is
%%% returned unchanged. If both are relative, a relative path is always
%%% returned. If only one is absolute, `Path' is returned with dots
%%% expanded.
%%%
%%% ```
%%% "foo" = path:relative_to("/usr/local/foo", "/usr/local"),
%%% "/usr/local/foo" = path:relative_to("/usr/local/foo", "/etc"),
%%% "../foo/bar" = path:relative_to("tmp/foo/bar", "tmp/bat").
%%% '''
%%% @end
-spec relative_to(path(), path()) -> path().
relative_to(Path, Cwd) ->
    relative_to(Path, Cwd, []).

%%% @doc
%%% Like relative_to/2. With the `force' option, absolute paths are
%%% traversed up with `..' so that a relative path is always returned:
%%% `path:relative_to("/usr/foo", "/usr/local", [force])' is `"../foo"'.
%%% @end
-spec relative_to(path(), path(), [relative_to_opt()]) -> path().
relative_to(Path, Cwd, Opts) when is_list(Opts) ->
    SplitPath = filename:split(to_binary(Path)),
    SplitCwd = filename:split(to_binary(Cwd)),
    Force = proplists:get_bool(force, Opts),
    Result = case {is_absolute(SplitPath), is_absolute(SplitCwd)} of
        {true, true} ->
            P = expand_split(SplitPath),
            C = expand_split(SplitCwd),
            case Force of
                true -> relative_to_forced(P, C, P);
                false -> relative_to_unforced(P, C, P)
            end;
        {false, false} ->
            relative_to_forced(expand_relative(SplitPath, [], []),
                               expand_relative(SplitCwd, [], []), []);
        _ ->
            join_segments(expand_relative(SplitPath, [], []))
    end,
    as(Path, Result).

%%% @doc
%%% Returns the path relative to the current working directory.
%%% @end
-spec relative_to_cwd(path()) -> path().
relative_to_cwd(Path) ->
    relative_to_cwd(Path, []).

%%% @doc
%%% Returns the path relative to the current working directory, with
%%% the same options as relative_to/3. If the working directory cannot
%%% be retrieved, the path is returned unchanged.
%%% @end
-spec relative_to_cwd(path(), [relative_to_opt()]) -> path().
relative_to_cwd(Path, Opts) ->
    case file:get_cwd() of
        {ok, Cwd} -> relative_to(Path, Cwd, Opts);
        _ -> Path
    end.

%%% @doc
%%% Returns a relative path, sanitized against directory-traversal
%%% attacks, relative to the current working directory.
%%% @end
-spec safe_relative(path()) -> {ok, path()} | error.
safe_relative(Path) ->
    {ok, Cwd} = file:get_cwd(),
    safe_relative(Path, Cwd).

%%% @doc
%%% Returns a relative path that is protected from directory-traversal
%%% attacks.
%%%
%%% `.' and `..' components are expanded. Returns `error' if the path is
%%% absolute, if a `..' would go above `RelativeTo', or if a symbolic
%%% link in the path points above `RelativeTo'. This check is subject to
%%% time-of-check/time-of-use races if an attacker can change the file
%%% system.
%%% @end
-spec safe_relative(path(), path()) -> {ok, path()} | error.
safe_relative(Path, RelativeTo) ->
    case filelib:safe_relative_path(Path, RelativeTo) of
        unsafe -> error;
        Relative -> {ok, as(Path, Relative)}
    end.

%%% @doc
%%% Safely joins two paths.
%%%
%%% Returns `{ok, Path}' if `Right' is safe to append to `Left' (see
%%% safe_relative/2), `error' otherwise.
%%%
%%% ```
%%% {ok, "foo/bar"} = path:safe_join("foo", "bar"),
%%% error = path:safe_join("foo", "../bar"),
%%% error = path:safe_join("foo", "/bar").
%%% '''
%%% @end
-spec safe_join(path(), path()) -> {ok, path()} | error.
safe_join(Left, Right) ->
    case safe_relative(Right, Left) of
        {ok, <<>>} -> {ok, Left};
        {ok, []} -> {ok, Left};
        {ok, Rel} -> {ok, as(Left, join(Left, Rel))};
        error -> error
    end.

%%% @doc
%%% Converts the path to an absolute one, expanding any `.' and `..'
%%% components and a leading `~'. A relative path is expanded against
%%% the current working directory.
%%%
%%% Environment variables are not expanded.
%%% @end
-spec expand(path()) -> path().
expand(Path) ->
    {ok, Cwd} = file:get_cwd(),
    as(Path, expand_dot(filename:absname(expand_home(Path), to_binary(Cwd)))).

%%% @doc
%%% Expands the path relative to `RelativeTo', expanding any `.' and `..'
%%% components and a leading `~'. If the path is absolute, `RelativeTo'
%%% is ignored. `RelativeTo' is itself expanded first.
%%% @end
-spec expand(path(), path()) -> path().
expand(Path, RelativeTo) ->
    {ok, Cwd} = file:get_cwd(),
    Base = filename:absname(expand_home(RelativeTo), to_binary(Cwd)),
    as(Path, expand_dot(filename:absname(expand_home(Path), Base))).

%%% @doc
%%% Returns the type of the given path: `absolute', `relative' or
%%% `volumerelative' (Windows only).
%%% @end
-spec type(path()) -> path_type().
type(Path) ->
    filename:pathtype(Path).

%%% @doc
%%% Returns a list of files matching the given wildcard pattern.
%%% @end
-spec wildcard(path()) -> [string()].
wildcard(Pattern) ->
    filelib:wildcard(to_list(Pattern)).

%%% @doc
%%% Returns a list of files matching the given wildcard pattern in the
%%% given directory.
%%% @end
-spec wildcard(path(), path()) -> [string()].
wildcard(Pattern, Dir) ->
    filelib:wildcard(to_list(Pattern), to_list(Dir)).

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

to_list(Path) when is_binary(Path) -> unicode:characters_to_list(Path);
to_list(Path) when is_list(Path) -> Path.

to_binary(Path) when is_binary(Path) -> Path;
to_binary(Path) when is_list(Path) -> unicode:characters_to_binary(Path).

%% Returns Result in the same type as Input.
as(Input, Result) when is_binary(Input) -> to_binary(Result);
as(_Input, Result) -> to_list(Result).

strip_root(<<"/", Rest/binary>>) -> strip_root(Rest);
strip_root(Path) -> Path.

remove_trailing_sep(<<>>) -> <<>>;
remove_trailing_sep(<<"/">>) -> <<"/">>;
remove_trailing_sep(Path) ->
    case binary:last(Path) of
        $/ -> binary:part(Path, 0, byte_size(Path) - 1);
        _ -> Path
    end.

is_absolute([Root | _]) -> filename:pathtype(Root) =:= absolute;
is_absolute([]) -> false.

join_segments([]) -> <<>>;
join_segments(Segments) -> filename:join(Segments).

expand_home(Path) ->
    case to_binary(Path) of
        <<"~">> -> home();
        <<"~/", _/binary>> = P -> <<(home())/binary, (binary:part(P, 1, byte_size(P) - 1))/binary>>;
        Other -> Other
    end.

home() ->
    case init:get_argument(home) of
        {ok, [[Home | _] | _]} -> to_binary(Home);
        _ ->
            case os:getenv("HOME") of
                false -> error(home_not_found);
                Home -> to_binary(Home)
            end
    end.

%% Expands dots in an absolute path, as in Elixir's Path.expand/1.
expand_dot(Path) ->
    [Head | Tail] = binary:split(Path, <<"/">>, [global]),
    iolist_to_binary(expand_dot(Tail, [<<Head/binary, "/">>])).

expand_dot([<<"..">> | T], [_, _ | Acc]) -> expand_dot(T, Acc);
expand_dot([<<"..">> | T], Acc) -> expand_dot(T, Acc);
expand_dot([<<".">> | T], Acc) -> expand_dot(T, Acc);
expand_dot([<<>> | T], Acc) -> expand_dot(T, Acc);
expand_dot([H | T], Acc) -> expand_dot(T, [<<"/">>, H | Acc]);
expand_dot([], [<<"/">>, Head | Acc]) -> lists:reverse([Head | Acc]);
expand_dot([], Acc) -> lists:reverse(Acc).

expand_split([Head | Tail]) -> expand_split(Tail, [Head]).

expand_split([<<"..">> | T], [_, Last | Acc]) -> expand_split(T, [Last | Acc]);
expand_split([<<"..">> | T], Acc) -> expand_split(T, Acc);
expand_split([<<".">> | T], Acc) -> expand_split(T, Acc);
expand_split([H | T], Acc) -> expand_split(T, [H | Acc]);
expand_split([], Acc) -> lists:reverse(Acc).

expand_relative([<<"..">> | T], [_ | Acc], Up) -> expand_relative(T, Acc, Up);
expand_relative([<<"..">> | T], Acc, Up) -> expand_relative(T, Acc, [<<"..">> | Up]);
expand_relative([<<".">> | T], Acc, Up) -> expand_relative(T, Acc, Up);
expand_relative([H | T], Acc, Up) -> expand_relative(T, [H | Acc], Up);
expand_relative([], [], []) -> [<<".">>];
expand_relative([], Acc, Up) -> Up ++ lists:reverse(Acc).

relative_to_unforced(Path, Path, _Original) -> <<".">>;
relative_to_unforced([H | T1], [H | T2], Original) -> relative_to_unforced(T1, T2, Original);
relative_to_unforced([_ | _] = L1, [], _Original) -> join_segments(L1);
relative_to_unforced(_, _, Original) -> join_segments(Original).

relative_to_forced(Path, Path, _Original) -> <<".">>;
relative_to_forced([<<".">>], _Path, _Original) -> <<".">>;
relative_to_forced(Path, [<<".">>], _Original) -> join_segments(Path);
relative_to_forced([H | T1], [H | T2], Original) -> relative_to_forced(T1, T2, Original);
relative_to_forced(Original, _, Original) -> join_segments(Original);
relative_to_forced(L1, L2, _Original) ->
    join_segments(lists:duplicate(length(L2), <<"..">>) ++ L1).
