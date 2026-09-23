%%% @doc
%%% URI parsing and manipulation module inspired by Elixir's URI module.
%%%
%%% This module provides functions for parsing, manipulating, and encoding URIs.
%%% A URI is represented as a map with the standard components: scheme,
%%% userinfo, host, port, path, query and fragment. Missing components are
%%% `undefined'.
%%%
%%% Examples:
%%% ```
%%% URI = uri:parse("https://user:pass@example.com:8080/path?query=value#fragment"),
%%% <<"https://example.com/a/c">> = uri:to_string(uri:merge("https://example.com/a/b", "c")),
%%% <<"name=John+Doe&age=30">> = uri:encode_query([{name, "John Doe"}, {age, 30}]).
%%% '''
%%% @end
-module(uri).

%% API
-export([parse/1, new/1, to_string/1]).
-export([encode/1, encode/2, decode/1]).
-export([encode_www_form/1, decode_www_form/1]).
-export([encode_query/1, encode_query/2, decode_query/1, decode_query/2]).
-export([char_reserved/1, char_unreserved/1, char_unescaped/1]).
-export([default_port/1, default_port/2]).
-export([merge/2, resolve/2]).
-export([append_query/2, append_path/2]).
-export([valid/1, scheme/1, userinfo/1, host/1, port/1, path/1, query/1, fragment/1]).

%% Types
-type uri() :: #{
    scheme => binary() | undefined,
    userinfo => binary() | undefined,
    host => binary() | undefined,
    port => non_neg_integer() | undefined,
    path => binary() | undefined,
    query => binary() | undefined,
    fragment => binary() | undefined
}.

-type component() :: scheme | userinfo | host | port | path | query | fragment.
-type encode_type() :: path | query | fragment | userinfo.
-type query_encoding() :: www_form | rfc3986.

-export_type([uri/0, component/0, encode_type/0, query_encoding/0]).

-define(DEFAULT_PORTS, #{
    <<"ftp">> => 21, <<"sftp">> => 22, <<"tftp">> => 69,
    <<"http">> => 80, <<"https">> => 443, <<"ldap">> => 389,
    <<"ws">> => 80, <<"wss">> => 443
}).

-define(is_unreserved(C),
        ((C >= $0 andalso C =< $9) orelse (C >= $a andalso C =< $z) orelse
         (C >= $A andalso C =< $Z) orelse C =:= $~ orelse C =:= $_ orelse
         C =:= $- orelse C =:= $.)).

-define(is_hex(C),
        ((C >= $0 andalso C =< $9) orelse (C >= $a andalso C =< $f) orelse
         (C >= $A andalso C =< $F))).

%%% @doc
%%% Parses a URI into its components, without further validation.
%%%
%%% Both absolute and relative URIs are accepted. The scheme is downcased
%%% and, when no port is given, the default port for the scheme is filled
%%% in (see default_port/1). IPv6 hosts are returned without brackets.
%%% Use new/1 for strict RFC 3986 parsing.
%%% @end
-spec parse(string() | binary() | uri()) -> uri().
parse(URI) when is_map(URI) ->
    new(URI);
parse(String) when is_list(String) ->
    parse(unicode:characters_to_binary(String));
parse(String) when is_binary(String) ->
    %% From https://tools.ietf.org/html/rfc3986#appendix-B
    Regex = "^(([a-z][a-z0-9+\\-.]*):)?(//([^/?#]*))?([^?#]*)(\\?([^#]*))?(#(.*))?",
    {match, Parts} = re:run(String, Regex, [caseless, {capture, all, binary}]),
    [_Full, _SchemeColon, Scheme0, AuthorityWithSlashes, _Authority, Path | Rest] =
        pad(Parts, 10),
    [QueryWithMark, _Query, FragmentWithHash, Fragment0] = Rest,
    {UserInfo, Host, Port0} = split_authority(AuthorityWithSlashes),
    Scheme = case nilify(Scheme0) of
        undefined -> undefined;
        S -> string:lowercase(S)
    end,
    Port = case {Port0, Scheme} of
        {undefined, undefined} -> undefined;
        {undefined, _} -> default_port(Scheme);
        _ -> Port0
    end,
    #{scheme => Scheme,
      userinfo => UserInfo,
      host => Host,
      port => Port,
      path => nilify(Path),
      query => case QueryWithMark of <<"?", Q/binary>> -> Q; _ -> undefined end,
      fragment => case FragmentWithHash of <<"#", _/binary>> -> Fragment0; _ -> undefined end}.

%%% @doc
%%% Creates a URI.
%%%
%%% Given a map of components, returns a URI with any missing component
%%% set to `undefined'.
%%%
%%% Given a string, parses it strictly according to RFC 3986 and returns
%%% `{ok, URI}' or `{error, Part}' with the part that could not be parsed.
%%% Like parse/1, the scheme is downcased and the default port filled in.
%%% @end
-spec new(map()) -> uri();
         (binary() | string()) -> {ok, uri()} | {error, binary()}.
new(Components) when is_map(Components) ->
    maps:merge(empty(), maps:with(components(), Components));
new(String) when is_list(String) ->
    new(unicode:characters_to_binary(String));
new(String) when is_binary(String) ->
    case uri_string:parse(String) of
        #{} = Map -> {ok, uri_from_map(Map)};
        {error, _Reason, Part} -> {error, unicode:characters_to_binary(Part)}
    end.

%%% @doc
%%% Converts a URI map back to a string.
%%%
%%% The port is omitted when it is the default port for the scheme, and
%%% IPv6 hosts are wrapped in brackets. Raises `badarg' if the URI has a
%%% host and a path that is neither empty nor absolute.
%%% @end
-spec to_string(uri()) -> binary().
to_string(URI) when is_map(URI) ->
    #{scheme := Scheme, userinfo := UserInfo, host := Host, port := Port,
      path := Path, query := Query, fragment := Fragment} = new(URI),
    case {Host, Path} of
        {undefined, _} -> ok;
        {_, undefined} -> ok;
        {_, <<>>} -> ok;
        {_, <<"/", _/binary>>} -> ok;
        _ -> error({badarg, {path_must_be_absolute, URI}})
    end,
    Authority = case Host of
        undefined ->
            [];
        _ ->
            ["//",
             [[UserInfo, "@"] || UserInfo =/= undefined],
             case binary:match(Host, <<":">>) of
                 nomatch -> Host;
                 _ -> ["[", Host, "]"]
             end,
             [[":", integer_to_binary(Port)]
              || Port =/= undefined,
                 Scheme =:= undefined orelse default_port(Scheme) =/= Port]]
    end,
    iolist_to_binary([
        [[Scheme, ":"] || Scheme =/= undefined],
        Authority,
        [Path || Path =/= undefined],
        [["?", Query] || Query =/= undefined],
        [["#", Fragment] || Fragment =/= undefined]
    ]).

%%% @doc
%%% Percent-encodes all characters that require escaping in a URI.
%%%
%%% Reserved (such as `:' and `/') and unreserved characters are kept
%%% as-is. Same as `encode(String, fun uri:char_unescaped/1)'.
%%% @end
-spec encode(string() | binary()) -> binary().
encode(String) ->
    encode(String, fun char_unescaped/1).

%%% @doc
%%% Percent-encodes the characters of a string.
%%%
%%% The second argument is either a predicate that receives each byte and
%%% returns `true' when it should be kept as-is, or one of the component
%%% types `path', `query', `fragment' and `userinfo', which keep the
%%% characters allowed unescaped in that component.
%%% @end
-spec encode(string() | binary(), encode_type() | fun((byte()) -> boolean())) -> binary().
encode(String, Type) when is_list(String) ->
    encode(unicode:characters_to_binary(String), Type);
encode(Binary, Type) when is_binary(Binary), is_atom(Type) ->
    Safe = safe_chars(Type),
    encode(Binary, fun(C) -> lists:member(C, Safe) end);
encode(Binary, Predicate) when is_binary(Binary), is_function(Predicate, 1) ->
    << <<(percent(C, Predicate))/binary>> || <<C>> <= Binary >>.

%%% @doc
%%% Percent-unescapes a URI.
%%%
%%% Invalid escape sequences are kept as-is.
%%% @end
-spec decode(string() | binary()) -> binary().
decode(String) when is_list(String) ->
    decode(unicode:characters_to_binary(String));
decode(Binary) when is_binary(Binary) ->
    unpercent(Binary, <<>>, false).

%%% @doc
%%% Encodes a string as "x-www-form-urlencoded".
%%%
%%% Only unreserved characters are kept as-is, and spaces become `+'.
%%% @end
-spec encode_www_form(string() | binary()) -> binary().
encode_www_form(String) when is_list(String) ->
    encode_www_form(unicode:characters_to_binary(String));
encode_www_form(Binary) when is_binary(Binary) ->
    encode_unreserved(Binary, www_form).

%%% @doc
%%% Decodes a string as "x-www-form-urlencoded", turning `+' into spaces.
%%% @end
-spec decode_www_form(string() | binary()) -> binary().
decode_www_form(String) when is_list(String) ->
    decode_www_form(unicode:characters_to_binary(String));
decode_www_form(Binary) when is_binary(Binary) ->
    unpercent(Binary, <<>>, true).

%%% @doc
%%% Encodes a list of key-value pairs (or a map) into a query string,
%%% using the `www_form' encoding.
%%% @end
-spec encode_query([{term(), term()}] | map()) -> binary().
encode_query(Params) ->
    encode_query(Params, www_form).

%%% @doc
%%% Encodes a list of key-value pairs (or a map) into a query string.
%%%
%%% Keys and values may be binaries, strings, atoms or numbers. With
%%% `www_form' (the default) they are encoded with encode_www_form/1, so
%%% spaces become `+'. With `rfc3986' only unreserved characters are kept
%%% and spaces become `%20'.
%%% @end
-spec encode_query([{term(), term()}] | map(), query_encoding()) -> binary().
encode_query(Params, Encoding) when is_map(Params) ->
    encode_query(maps:to_list(Params), Encoding);
encode_query(Params, Encoding) when is_list(Params), (Encoding =:= www_form orelse Encoding =:= rfc3986) ->
    Mode = case Encoding of www_form -> www_form; rfc3986 -> percent end,
    Pairs = [[encode_unreserved(to_binary(K), Mode), "=", encode_unreserved(to_binary(V), Mode)]
             || {K, V} <- Params],
    iolist_to_binary(lists:join("&", Pairs)).

%%% @doc
%%% Decodes a query string into a list of `{Key, Value}' binaries, using
%%% the `www_form' encoding.
%%% @end
-spec decode_query(string() | binary()) -> [{binary(), binary()}].
decode_query(Query) ->
    decode_query(Query, www_form).

%%% @doc
%%% Decodes a query string into a list of `{Key, Value}' binaries.
%%%
%%% Unlike Elixir, which returns a map, pairs are returned in order and
%%% duplicate keys are kept. A key without `=' gets an empty value. With
%%% `www_form' (the default) `+' is decoded as a space; with `rfc3986' it
%%% is kept as-is.
%%% @end
-spec decode_query(string() | binary(), query_encoding()) -> [{binary(), binary()}].
decode_query(Query, Encoding) when is_list(Query) ->
    decode_query(unicode:characters_to_binary(Query), Encoding);
decode_query(Query, Encoding) when is_binary(Query), (Encoding =:= www_form orelse Encoding =:= rfc3986) ->
    Decode = case Encoding of
        www_form -> fun decode_www_form/1;
        rfc3986 -> fun decode/1
    end,
    [case binary:split(Pair, <<"=">>) of
         [K, V] -> {Decode(K), Decode(V)};
         [K] -> {Decode(K), <<>>}
     end
     || Pair <- binary:split(Query, <<"&">>, [global]), Pair =/= <<>>].

%%% @doc
%%% Checks if a character is reserved in a URI (RFC 3986, section 2.2).
%%% @end
-spec char_reserved(byte()) -> boolean().
char_reserved(C) ->
    lists:member(C, ":/?#[]@!$&'()*+,;=").

%%% @doc
%%% Checks if a character is unreserved in a URI (RFC 3986, section 2.3):
%%% alphanumerics and `~', `_', `-', `.'.
%%% @end
-spec char_unreserved(byte()) -> boolean().
char_unreserved(C) when ?is_unreserved(C) -> true;
char_unreserved(_) -> false.

%%% @doc
%%% Checks if a character is allowed unescaped in a URI, i.e. it is
%%% either reserved or unreserved.
%%% @end
-spec char_unescaped(byte()) -> boolean().
char_unescaped(C) ->
    char_reserved(C) orelse char_unreserved(C).

%%% @doc
%%% Returns the default port for the given scheme, or `undefined'.
%%%
%%% Built-in defaults: ftp 21, sftp 22, tftp 69, http 80, https 443,
%%% ldap 389, ws 80 and wss 443.
%%% @end
-spec default_port(binary()) -> non_neg_integer() | undefined.
default_port(Scheme) when is_binary(Scheme) ->
    persistent_term:get({?MODULE, default_port, Scheme},
                        maps:get(Scheme, ?DEFAULT_PORTS, undefined)).

%%% @doc
%%% Registers the default port for the given scheme, globally.
%%%
%%% This is backed by `persistent_term', so it should be called rarely,
%%% typically once at application start.
%%% @end
-spec default_port(binary(), non_neg_integer()) -> ok.
default_port(Scheme, Port) when is_binary(Scheme), is_integer(Port), Port >= 0 ->
    persistent_term:put({?MODULE, default_port, Scheme}, Port).

%%% @doc
%%% Merges a relative reference onto a base URI as per RFC 3986,
%%% section 5.2, including removal of `.' and `..' segments.
%%%
%%% Both arguments may be URI maps or strings. The base must be absolute
%%% (have a scheme), otherwise `badarg' is raised.
%%% @end
-spec merge(uri() | string() | binary(), uri() | string() | binary()) -> uri().
merge(Base, Rel) when not is_map(Base) ->
    merge(parse(Base), Rel);
merge(Base, Rel) when not is_map(Rel) ->
    merge(Base, parse(Rel));
merge(Base0, Rel0) ->
    Base = new(Base0),
    Rel = new(Rel0),
    case {Base, Rel} of
        {#{scheme := undefined}, _} ->
            error({badarg, {must_merge_onto_absolute_uri, Base0}});
        {_, #{scheme := S, path := P}} when S =/= undefined ->
            Rel#{path := remove_dot_segments(P)};
        {_, #{host := H, path := P}} when H =/= undefined ->
            Rel#{scheme := maps:get(scheme, Base), path := remove_dot_segments(P)};
        {_, #{path := undefined, query := Q, fragment := F}} ->
            Base#{query := case Q of undefined -> maps:get(query, Base); _ -> Q end,
                  fragment := F};
        {#{host := undefined, path := undefined}, #{path := P, query := Q, fragment := F}} ->
            Base#{path := remove_dot_segments(P), query := Q, fragment := F};
        {#{path := BP}, #{path := P, query := Q, fragment := F}} ->
            Base#{path := merge_paths(BP, P), query := Q, fragment := F}
    end.

%%% @doc
%%% Resolves a relative URI against a base URI. Same as merge/2.
%%% @end
-spec resolve(uri() | string() | binary(), uri() | string() | binary()) -> uri().
resolve(Base, Rel) ->
    merge(Base, Rel).

%%% @doc
%%% Appends a query string to the URI's query.
%%%
%%% The query is not encoded; use encode_query/1 or encode_www_form/1.
%%% @end
-spec append_query(uri(), binary() | string()) -> uri().
append_query(URI, Query) when is_list(Query) ->
    append_query(URI, unicode:characters_to_binary(Query));
append_query(URI0, Query) when is_map(URI0), is_binary(Query) ->
    URI = new(URI0),
    case maps:get(query, URI) of
        Current when Current =:= undefined; Current =:= <<>> ->
            URI#{query := Query};
        Current ->
            case binary:last(Current) of
                $& -> URI#{query := <<Current/binary, Query/binary>>};
                _ -> URI#{query := <<Current/binary, "&", Query/binary>>}
            end
    end.

%%% @doc
%%% Appends a path to the URI's path.
%%%
%%% The path must start with `/' (but not `//') and must not contain a
%%% query string or fragment; otherwise `badarg' is raised.
%%% @end
-spec append_path(uri(), binary() | string()) -> uri().
append_path(URI, Path) when is_list(Path) ->
    append_path(URI, unicode:characters_to_binary(Path));
append_path(_URI, <<"//", _/binary>> = Path) ->
    error({badarg, {path_cannot_start_with_double_slash, Path}});
append_path(URI0, <<"/", Rest/binary>> = All) when is_map(URI0) ->
    URI = new(URI0),
    case maps:get(path, URI) of
        undefined -> URI#{path := All};
        <<>> -> URI#{path := All};
        Path ->
            case binary:last(Path) of
                $/ -> URI#{path := <<Path/binary, Rest/binary>>};
                _ -> URI#{path := <<Path/binary, All/binary>>}
            end
    end;
append_path(_URI, Path) when is_binary(Path) ->
    error({badarg, {path_must_start_with_slash, Path}}).

%%% @doc
%%% Checks if a URI is valid according to basic URI syntax rules.
%%%
%%% A map is valid when all its components have the right types. A string
%%% is valid when it can be parsed by new/1.
%%% @end
-spec valid(uri() | string() | binary()) -> boolean().
valid(URI) when is_map(URI) ->
    lists:all(fun({K, V}) -> valid_component(K, V) end, maps:to_list(URI));
valid(URIString) when is_list(URIString); is_binary(URIString) ->
    try new(URIString) of
        {ok, _} -> true;
        {error, _} -> false
    catch
        _:_ -> false
    end.

%%% @doc
%%% Extracts the scheme from a URI.
%%% @end
-spec scheme(uri()) -> binary() | undefined.
scheme(URI) when is_map(URI) ->
    maps:get(scheme, URI, undefined).

%%% @doc
%%% Extracts the userinfo from a URI.
%%% @end
-spec userinfo(uri()) -> binary() | undefined.
userinfo(URI) when is_map(URI) ->
    maps:get(userinfo, URI, undefined).

%%% @doc
%%% Extracts the host from a URI.
%%% @end
-spec host(uri()) -> binary() | undefined.
host(URI) when is_map(URI) ->
    maps:get(host, URI, undefined).

%%% @doc
%%% Extracts the port from a URI.
%%% @end
-spec port(uri()) -> non_neg_integer() | undefined.
port(URI) when is_map(URI) ->
    maps:get(port, URI, undefined).

%%% @doc
%%% Extracts the path from a URI.
%%% @end
-spec path(uri()) -> binary() | undefined.
path(URI) when is_map(URI) ->
    maps:get(path, URI, undefined).

%%% @doc
%%% Extracts the query from a URI.
%%% @end
-spec query(uri()) -> binary() | undefined.
query(URI) when is_map(URI) ->
    maps:get(query, URI, undefined).

%%% @doc
%%% Extracts the fragment from a URI.
%%% @end
-spec fragment(uri()) -> binary() | undefined.
fragment(URI) when is_map(URI) ->
    maps:get(fragment, URI, undefined).

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

components() ->
    [scheme, userinfo, host, port, path, query, fragment].

empty() ->
    maps:from_list([{K, undefined} || K <- components()]).

%% re:run/3 omits trailing unmatched groups
pad(List, N) when length(List) >= N -> List;
pad(List, N) -> List ++ lists:duplicate(N - length(List), <<>>).

nilify(<<>>) -> undefined;
nilify(Other) -> Other.

split_authority(<<>>) ->
    {undefined, undefined, undefined};
split_authority(<<"//">>) ->
    {undefined, <<>>, undefined};
split_authority(<<"//", Authority/binary>>) ->
    Regex = "(^(.*)@)?(\\[[a-zA-Z0-9:.]*\\]|[^:]*)(:(\\d*))?",
    {match, Parts} = re:run(Authority, Regex, [{capture, all, binary}]),
    [_, _, UserInfo, Host0, _, Port] = pad(Parts, 6),
    Host = case nilify(Host0) of
        undefined -> undefined;
        H -> string:trim(string:trim(H, leading, "["), trailing, "]")
    end,
    {nilify(UserInfo), Host,
     case Port of <<>> -> undefined; _ -> binary_to_integer(Port) end}.

uri_from_map(Map0) ->
    Map = maps:map(fun(_, V) when is_list(V) -> unicode:characters_to_binary(V);
                      (_, V) -> V end, Map0),
    URI = new(case Map of
                  #{path := <<>>} -> maps:remove(path, Map);
                  _ -> Map
              end),
    case Map of
        #{scheme := Scheme0} ->
            Scheme = string:lowercase(Scheme0),
            case Map of
                #{port := Port} when is_integer(Port) -> URI#{scheme := Scheme};
                _ -> URI#{scheme := Scheme, port := default_port(Scheme)}
            end;
        #{port := undefined} ->
            URI#{port := undefined};
        _ ->
            URI
    end.

safe_chars(path) ->
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:@!/";
safe_chars(query) ->
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:@?/=";
safe_chars(fragment) ->
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:@?/";
safe_chars(userinfo) ->
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:".

percent(C, Predicate) ->
    case Predicate(C) of
        true -> <<C>>;
        _ -> <<"%", (hex(C bsr 4)), (hex(C band 15))>>
    end.

hex(N) when N =< 9 -> N + $0;
hex(N) -> N + $A - 10.

encode_unreserved(Binary, Mode) ->
    << <<(case C of
              $\s when Mode =:= www_form -> <<"+">>;
              _ when ?is_unreserved(C) -> <<C>>;
              _ -> <<"%", (hex(C bsr 4)), (hex(C band 15))>>
          end)/binary>> || <<C>> <= Binary >>.

unpercent(<<"+", Rest/binary>>, Acc, true) ->
    unpercent(Rest, <<Acc/binary, " ">>, true);
unpercent(<<"%", H1, H2, Rest/binary>>, Acc, Spaces) when ?is_hex(H1), ?is_hex(H2) ->
    unpercent(Rest, <<Acc/binary, ((hex_to_dec(H1) bsl 4) + hex_to_dec(H2))>>, Spaces);
unpercent(<<C, Rest/binary>>, Acc, Spaces) ->
    unpercent(Rest, <<Acc/binary, C>>, Spaces);
unpercent(<<>>, Acc, _Spaces) ->
    Acc.

hex_to_dec(N) when N >= $A, N =< $F -> N - $A + 10;
hex_to_dec(N) when N >= $a, N =< $f -> N - $a + 10;
hex_to_dec(N) -> N - $0.

to_binary(Value) when is_binary(Value) -> Value;
to_binary(Value) when is_list(Value) -> unicode:characters_to_binary(Value);
to_binary(Value) when is_atom(Value) -> atom_to_binary(Value);
to_binary(Value) when is_integer(Value) -> integer_to_binary(Value);
to_binary(Value) when is_float(Value) -> float_to_binary(Value, [short]).

%% RFC 3986, section 5.2.2-5.2.4, following Elixir's implementation.
merge_paths(undefined, RelPath) ->
    merge_paths(<<"/">>, RelPath);
merge_paths(<<>>, RelPath) ->
    merge_paths(<<"/">>, RelPath);
merge_paths(_, <<"/", _/binary>> = RelPath) ->
    remove_dot_segments(RelPath);
merge_paths(BasePath, RelPath) ->
    Segments = path_to_segments(BasePath) ++ ['+'] ++ path_to_segments(RelPath),
    join_reversed_segments(remove_dot_segments(Segments, [])).

remove_dot_segments(undefined) ->
    undefined;
remove_dot_segments(Path) ->
    join_reversed_segments(remove_dot_segments(path_to_segments(Path), [])).

path_to_segments(Path) ->
    case binary:split(Path, <<"/">>, [global]) of
        [<<>> | Tail] -> ['/' | Tail];
        Segments -> Segments
    end.

remove_dot_segments([], Acc) -> Acc;
remove_dot_segments(['/' | Tail], Acc) -> remove_dot_segments(Tail, ['/' | Acc]);
remove_dot_segments([_, '+' | Tail], Acc) -> remove_dot_segments(Tail, Acc);
remove_dot_segments([<<".">>], Acc) -> remove_dot_segments([], [<<>> | Acc]);
remove_dot_segments([<<".">> | Tail], Acc) -> remove_dot_segments(Tail, Acc);
remove_dot_segments([<<"..">> | Tail], ['/']) -> remove_dot_segments(Tail, ['/']);
remove_dot_segments([<<"..">>], [_ | Acc]) -> remove_dot_segments([], [<<>> | Acc]);
remove_dot_segments([<<"..">> | Tail], [_ | Acc]) -> remove_dot_segments(Tail, Acc);
remove_dot_segments([Head | Tail], Acc) -> remove_dot_segments(Tail, [Head | Acc]).

join_reversed_segments(['/']) ->
    <<"/">>;
join_reversed_segments(Segments) ->
    List = case lists:reverse(Segments) of
        ['/' | Tail] -> [<<>> | Tail];
        L -> L
    end,
    iolist_to_binary(lists:join(<<"/">>, List)).

valid_component(port, V) -> V =:= undefined orelse (is_integer(V) andalso V >= 0);
valid_component(K, V) when K =:= scheme; K =:= userinfo; K =:= host; K =:= path;
                           K =:= query; K =:= fragment ->
    V =:= undefined orelse is_binary(V);
valid_component(_, _) -> false.
