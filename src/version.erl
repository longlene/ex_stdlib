%%% @doc
%%% Semantic versioning (https://semver.org), inspired by Elixir's Version
%%% module.
%%%
%%% A version is a map with the keys `major', `minor', `patch', `pre' (a
%%% list of pre-release identifiers, integers or binaries) and `build' (a
%%% binary or `undefined'):
%%%
%%% ```
%%% {ok, #{major := 2, minor := 0, patch := 1, pre := [<<"alpha">>, 1]}} =
%%%     version:parse(<<"2.0.1-alpha.1">>),
%%% lt = version:compare(<<"1.0.0-beta">>, <<"1.0.0-rc1">>),
%%% true = version:match(<<"2.1.6">>, <<"~> 2.1.2">>).
%%% '''
%%%
%%% == Requirements ==
%%%
%%% A requirement is made of one or more operator/version pairs joined by
%%% `and' or `or', such as `">= 2.0.0 and < 2.1.0"'. The operators are
%%% `==', `!=' (deprecated in Elixir), `>', `>=', `<', `<=' and `~>'.
%%% A version without an operator means `=='.
%%%
%%% `~>' allows the last given component to increase:
%%% <ul>
%%% <li>`~> 2.0.0' is `>= 2.0.0 and < 2.1.0-0'</li>
%%% <li>`~> 2.1.2' is `>= 2.1.2 and < 2.2.0-0'</li>
%%% <li>`~> 2.1' is `>= 2.1.0 and < 3.0.0-0'</li>
%%% <li>`~> 2.1-beta' is `>= 2.1.0-beta and < 3.0.0-0'</li>
%%% </ul>
%%%
%%% Build segments (`+...') are ignored when comparing and matching.
%%% @end
-module(version).

%% API
-export([parse/1, parse_requirement/1, compile_requirement/1]).
-export([compare/2, match/2, match/3]).
-export([to_string/1]).

-type pre_identifier() :: non_neg_integer() | binary().
-type version() :: #{major := non_neg_integer(),
                     minor := non_neg_integer(),
                     patch := non_neg_integer(),
                     pre := [pre_identifier()],
                     build := binary() | undefined}.
-opaque requirement() :: {version_requirement, binary(), [atom() | matchable()]}.
-type matchable() :: {non_neg_integer(), non_neg_integer(), non_neg_integer() | undefined,
                      [pre_identifier()], boolean() | [binary()]}.
-type match_option() :: {allow_pre, boolean()}.

-export_type([version/0, requirement/0, pre_identifier/0, match_option/0]).

-define(MAX_DIGITS, 14).

%%% @doc
%%% Parses a version string.
%%%
%%% ```
%%% {ok, #{major := 2, minor := 0, patch := 1, pre := [<<"alpha1">>]}} = version:parse("2.0.1-alpha1"),
%%% error = version:parse("2.0-alpha1").
%%% '''
%%% @end
-spec parse(binary() | string()) -> {ok, version()} | error.
parse(String) when is_list(String) ->
    parse(unicode:characters_to_binary(String));
parse(String) when is_binary(String) ->
    case parse_version(String, false) of
        {ok, {Major, Minor, Patch, Pre, BuildParts}} ->
            Build = case BuildParts of
                [] -> undefined;
                _ -> iolist_to_binary(lists:join(<<".">>, BuildParts))
            end,
            {ok, #{major => Major, minor => Minor, patch => Patch, pre => Pre, build => Build}};
        error ->
            error
    end.

%%% @doc
%%% Parses a requirement string.
%%%
%%% ```
%%% {ok, Req} = version:parse_requirement(">= 1.0.0 and < 2.0.0"),
%%% error = version:parse_requirement("== == 2.0.1").
%%% '''
%%% @end
-spec parse_requirement(binary() | string()) -> {ok, requirement()} | error.
parse_requirement(String) when is_list(String) ->
    parse_requirement(unicode:characters_to_binary(String));
parse_requirement(String) when is_binary(String) ->
    case revert_lexed(lexer(String, <<>>, []), []) of
        {ok, Lexed} -> {ok, {version_requirement, String, Lexed}};
        error -> error
    end.

%%% @doc
%%% Compiles a requirement for faster matching. Requirements are already
%%% stored in their matching form, so this returns it unchanged; it exists
%%% for API compatibility.
%%% @end
-spec compile_requirement(requirement()) -> requirement().
compile_requirement({version_requirement, _, _} = Requirement) ->
    Requirement.

%%% @doc
%%% Compares two versions, returning `gt', `eq' or `lt'.
%%%
%%% Pre-releases are lower than their release; numeric pre-release
%%% identifiers are compared numerically and lower than alphanumeric ones.
%%% Build segments are ignored. Raises `{invalid_version, V}' if a version
%%% string cannot be parsed.
%%%
%%% ```
%%% gt = version:compare("2.0.1-alpha1", "2.0.0"),
%%% gt = version:compare("1.0.0-10", "1.0.0-2"),
%%% eq = version:compare("2.0.1+build0", "2.0.1").
%%% '''
%%% @end
-spec compare(version() | binary() | string(), version() | binary() | string()) -> gt | eq | lt.
compare(Version1, Version2) ->
    compare_matchable(to_matchable(Version1, true), to_matchable(Version2, true)).

%%% @doc
%%% Checks if the version matches the requirement, allowing pre-releases.
%%% @end
-spec match(version() | binary() | string(), requirement() | binary() | string()) -> boolean().
match(Version, Requirement) ->
    match(Version, Requirement, []).

%%% @doc
%%% Checks if the version matches the requirement.
%%%
%%% With `{allow_pre, false}', pre-release versions do not match the
%%% `~>', `>' and `>=' operators unless the requirement's version is itself
%%% a pre-release. Raises `{invalid_version, V}' or
%%% `{invalid_requirement, R}' if a string cannot be parsed.
%%%
%%% ```
%%% true = version:match("2.1.6-dev", "~> 2.1.2"),
%%% false = version:match("2.1.6-dev", "~> 2.1.2", [{allow_pre, false}]).
%%% '''
%%% @end
-spec match(version() | binary() | string(), requirement() | binary() | string(),
            [match_option()] | #{allow_pre => boolean()}) -> boolean().
match(Version, Requirement, Opts) when is_map(Opts) ->
    match(Version, Requirement, maps:to_list(Opts));
match(Version, {version_requirement, _, [Op, Req | Rest]}, Opts) when is_list(Opts) ->
    Matchable = to_matchable(Version, proplists:get_value(allow_pre, Opts, true)),
    match_lexed(Rest, Matchable, match_op(Op, Req, Matchable));
match(Version, Requirement, Opts) ->
    case parse_requirement(Requirement) of
        {ok, Req} -> match(Version, Req, Opts);
        error -> error({invalid_requirement, Requirement})
    end.

%%% @doc
%%% Converts a version to a string.
%%%
%%% ```
%%% <<"1.14.0-rc.0+build0">> = version:to_string(Version).
%%% '''
%%% @end
-spec to_string(version() | requirement()) -> binary().
to_string({version_requirement, Source, _}) ->
    Source;
to_string(#{major := Major, minor := Minor, patch := Patch} = Version) ->
    Pre = case maps:get(pre, Version, []) of
        [] -> [];
        Ids -> ["-", lists:join(".", [pre_to_iodata(Id) || Id <- Ids])]
    end,
    Build = case maps:get(build, Version, undefined) of
        undefined -> [];
        B -> ["+", B]
    end,
    iolist_to_binary([integer_to_binary(Major), ".", integer_to_binary(Minor), ".",
                      integer_to_binary(Patch), Pre, Build]).

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

pre_to_iodata(Id) when is_integer(Id) -> integer_to_binary(Id);
pre_to_iodata(Id) when is_binary(Id) -> Id.

to_matchable(#{major := Major, minor := Minor, patch := Patch} = Version, AllowPre) ->
    {Major, Minor, Patch, maps:get(pre, Version, []), AllowPre};
to_matchable(String, AllowPre) when is_binary(String); is_list(String) ->
    Bin = unicode:characters_to_binary(String),
    case parse_version(Bin, false) of
        {ok, {Major, Minor, Patch, Pre, _Build}} -> {Major, Minor, Patch, Pre, AllowPre};
        error -> error({invalid_version, String})
    end.

match_lexed(['and', Op, Req | Rest], Version, Acc) ->
    match_lexed(Rest, Version, Acc andalso match_op(Op, Req, Version));
match_lexed(['or', Op, Req | Rest], Version, Acc) ->
    Acc orelse match_lexed(Rest, Version, match_op(Op, Req, Version));
match_lexed([], _Version, Acc) ->
    Acc.

match_op('==', Req, Version) ->
    compare_matchable(Version, Req) =:= eq;
match_op('!=', Req, Version) ->
    compare_matchable(Version, Req) =/= eq;
match_op('~>', {Major, Minor, undefined, ReqPre, _}, {_, _, _, Pre, AllowPre} = Version) ->
    compare_matchable(Version, {Major, Minor, 0, ReqPre, undefined}) =/= lt andalso
        compare_matchable(Version, {Major + 1, 0, 0, [0], undefined}) =:= lt andalso
        allow_pre(AllowPre, ReqPre, Pre);
match_op('~>', {Major, Minor, _, ReqPre, _} = Req, {_, _, _, Pre, AllowPre} = Version) ->
    compare_matchable(Version, Req) =/= lt andalso
        compare_matchable(Version, {Major, Minor + 1, 0, [0], undefined}) =:= lt andalso
        allow_pre(AllowPre, ReqPre, Pre);
match_op('>', {_, _, _, ReqPre, _} = Req, {_, _, _, Pre, AllowPre} = Version) ->
    compare_matchable(Version, Req) =:= gt andalso allow_pre(AllowPre, ReqPre, Pre);
match_op('>=', {_, _, _, ReqPre, _} = Req, {_, _, _, Pre, AllowPre} = Version) ->
    compare_matchable(Version, Req) =/= lt andalso allow_pre(AllowPre, ReqPre, Pre);
match_op('<', Req, Version) ->
    compare_matchable(Version, Req) =:= lt;
match_op('<=', Req, Version) ->
    compare_matchable(Version, Req) =/= gt.

allow_pre(AllowPre, ReqPre, Pre) ->
    AllowPre orelse ReqPre =/= [] orelse Pre =:= [].

compare_matchable({Major1, Minor1, Patch1, Pre1, _}, {Major2, Minor2, Patch2, Pre2, _}) ->
    if
        Major1 > Major2 -> gt;
        Major1 < Major2 -> lt;
        Minor1 > Minor2 -> gt;
        Minor1 < Minor2 -> lt;
        Patch1 > Patch2 -> gt;
        Patch1 < Patch2 -> lt;
        Pre1 =:= [], Pre2 =/= [] -> gt;
        Pre1 =/= [], Pre2 =:= [] -> lt;
        Pre1 > Pre2 -> gt;
        Pre1 < Pre2 -> lt;
        true -> eq
    end.

%% Requirement lexer, ported from Elixir's Version.Parser. Tokens are
%% accumulated in reverse order.
lexer(<<">=", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['>=' | prepend_buffer(Buffer, Acc)]);
lexer(<<"<=", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['<=' | prepend_buffer(Buffer, Acc)]);
lexer(<<"~>", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['~>' | prepend_buffer(Buffer, Acc)]);
lexer(<<">", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['>' | prepend_buffer(Buffer, Acc)]);
lexer(<<"<", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['<' | prepend_buffer(Buffer, Acc)]);
lexer(<<"==", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['==' | prepend_buffer(Buffer, Acc)]);
lexer(<<"!=", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['!=' | prepend_buffer(Buffer, Acc)]);
lexer(<<" or ", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['or' | prepend_buffer(Buffer, Acc)]);
lexer(<<" and ", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, ['and' | prepend_buffer(Buffer, Acc)]);
lexer(<<" ", Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<>>, prepend_buffer(Buffer, Acc));
lexer(<<C, Rest/binary>>, Buffer, Acc) -> lexer(Rest, <<Buffer/binary, C>>, Acc);
lexer(<<>>, Buffer, Acc) -> prepend_buffer(Buffer, Acc).

%% A version not preceded by an operator gets an implicit '=='.
prepend_buffer(<<>>, Acc) -> Acc;
prepend_buffer(Buffer, [Head | _] = Acc) when is_atom(Head), Head =/= 'and', Head =/= 'or' ->
    [Buffer | Acc];
prepend_buffer(Buffer, Acc) -> [Buffer, '==' | Acc].

revert_lexed([Version, Op, Cond | Rest], Acc)
  when is_binary(Version), is_atom(Op), (Cond =:= 'or' orelse Cond =:= 'and') ->
    case validate_requirement(Op, Version) of
        {ok, V} -> revert_lexed(Rest, [Cond, Op, V | Acc]);
        error -> error
    end;
revert_lexed([Version, Op], Acc) when is_binary(Version), is_atom(Op) ->
    case validate_requirement(Op, Version) of
        {ok, V} -> {ok, [Op, V | Acc]};
        error -> error
    end;
revert_lexed(_Rest, _Acc) ->
    error.

%% Only '~>' accepts a version without the patch component.
validate_requirement(Op, Version) ->
    case parse_version(Version, true) of
        {ok, V} when Op =:= '~>' -> {ok, V};
        {ok, {_, _, Patch, _, _} = V} when is_integer(Patch) -> {ok, V};
        _ -> error
    end.

parse_version(String, Approximate) ->
    {VersionWithPre, Build} = split2(String, <<"+">>),
    {Version, Pre} = split2(VersionWithPre, <<"-">>),
    case binary:split(Version, <<".">>, [global]) of
        [Major, Minor | PatchPart] when length(PatchPart) =< 1 ->
            Patch = case PatchPart of [] -> undefined; [P] -> P end,
            try
                {ok, {require_digits(Major), require_digits(Minor),
                      maybe_patch(Patch, Approximate),
                      convert_parts_to_integer(optional_dot_separated(Pre)),
                      optional_dot_separated(Build)}}
            catch
                throw:invalid -> error
            end;
        _ ->
            error
    end.

split2(String, Sep) ->
    case binary:split(String, Sep) of
        [A, B] -> {A, B};
        [A] -> {A, undefined}
    end.

require_digits(String) ->
    case leading_zero(String) orelse byte_size(String) > ?MAX_DIGITS of
        true -> throw(invalid);
        false -> parse_digits(String)
    end.

leading_zero(<<"0", _, _/binary>>) -> true;
leading_zero(_) -> false.

parse_digits(<<>>) -> throw(invalid);
parse_digits(String) ->
    case all_digits(String) of
        true -> binary_to_integer(String);
        false -> throw(invalid)
    end.

maybe_patch(undefined, true) -> undefined;
maybe_patch(undefined, false) -> throw(invalid);
maybe_patch(Patch, _) -> require_digits(Patch).

optional_dot_separated(undefined) ->
    [];
optional_dot_separated(String) ->
    Parts = binary:split(String, <<".">>, [global]),
    case lists:all(fun(P) -> P =/= <<>> andalso valid_identifier(P) end, Parts) of
        true -> Parts;
        false -> throw(invalid)
    end.

convert_parts_to_integer(Parts) ->
    [case all_digits(Part) of
         true when byte_size(Part) > ?MAX_DIGITS -> throw(invalid);
         true ->
             leading_zero(Part) andalso throw(invalid),
             binary_to_integer(Part);
         false -> Part
     end || Part <- Parts].

all_digits(<<C, Rest/binary>>) when C >= $0, C =< $9 -> all_digits(Rest);
all_digits(<<>>) -> true;
all_digits(_) -> false.

valid_identifier(<<C, Rest/binary>>)
  when C >= $0, C =< $9; C >= $a, C =< $z; C >= $A, C =< $Z; C =:= $- ->
    valid_identifier(Rest);
valid_identifier(<<>>) -> true;
valid_identifier(_) -> false.
