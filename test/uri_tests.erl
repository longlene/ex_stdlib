%%% @doc
%%% Test suite for the uri module.
%%% @end
-module(uri_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

uri_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_parse_simple_uri/0,
      fun test_parse_complete_uri/0,
      fun test_parse_relative_uri/0,
      fun test_new_uri/0,
      fun test_to_string/0,
      fun test_encode_decode/0,
      fun test_encode_query/0,
      fun test_decode_query/0,
      fun test_merge/0,
      fun test_component_extractors/0,
      fun test_valid/0,
      fun test_edge_cases/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    ok.

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_parse_simple_uri() ->
    URI = uri:parse("https://example.com"),
    ?assertEqual(<<"https">>, maps:get(scheme, URI)),
    ?assertEqual(<<"example.com">>, maps:get(host, URI)),
    ?assertEqual(undefined, maps:get(port, URI)),
    Path = maps:get(path, URI),
    ?assert(Path =:= undefined orelse Path =:= <<>>),
    ?assertEqual(undefined, maps:get(query, URI)),
    ?assertEqual(undefined, maps:get(fragment, URI)).

test_parse_complete_uri() ->
    URIString = "https://user:pass@example.com:8080/path/to/resource?query=value&foo=bar#section",
    URI = uri:parse(URIString),

    ?assertEqual(<<"https">>, maps:get(scheme, URI)),
    ?assertEqual(<<"user:pass">>, maps:get(userinfo, URI)),
    ?assertEqual(<<"example.com">>, maps:get(host, URI)),
    ?assertEqual(8080, maps:get(port, URI)),
    ?assertEqual(<<"/path/to/resource">>, maps:get(path, URI)),
    ?assertEqual(<<"query=value&foo=bar">>, maps:get(query, URI)),
    ?assertEqual(<<"section">>, maps:get(fragment, URI)).

test_parse_relative_uri() ->
    URI = uri:parse("/path/to/resource?query=value"),
    ?assertEqual(undefined, maps:get(scheme, URI)),
    ?assertEqual(undefined, maps:get(host, URI)),
    ?assertEqual(<<"/path/to/resource">>, maps:get(path, URI)),
    ?assertEqual(<<"query=value">>, maps:get(query, URI)).

test_new_uri() ->
    Components = #{
        scheme => <<"https">>,
        host => <<"example.com">>,
        port => 8080,
        path => <<"/api/v1">>,
        query => <<"param=value">>
    },
    URI = uri:new(Components),

    ?assertEqual(<<"https">>, maps:get(scheme, URI)),
    ?assertEqual(<<"example.com">>, maps:get(host, URI)),
    ?assertEqual(8080, maps:get(port, URI)),
    ?assertEqual(<<"/api/v1">>, maps:get(path, URI)),
    ?assertEqual(<<"param=value">>, maps:get(query, URI)),
    ?assertEqual(undefined, maps:get(userinfo, URI)),
    ?assertEqual(undefined, maps:get(fragment, URI)).

test_to_string() ->
    URI = #{
        scheme => <<"https">>,
        userinfo => <<"user:pass">>,
        host => <<"example.com">>,
        port => 8080,
        path => <<"/path">>,
        query => <<"q=v">>,
        fragment => <<"section">>
    },
    URIString = uri:to_string(URI),
    Expected = <<"https://user:pass@example.com:8080/path?q=v#section">>,
    ?assertEqual(Expected, URIString).

test_encode_decode() ->
    % Test path encoding
    Encoded = uri:encode("hello world/path", path),
    ?assertEqual(<<"hello%20world/path">>, Encoded),

    % Test query encoding
    QueryEncoded = uri:encode("param=value with spaces", query),
    ?assertEqual(<<"param=value%20with%20spaces">>, QueryEncoded),

    % Test decoding
    Decoded = uri:decode("hello%20world"),
    ?assertEqual(<<"hello world">>, Decoded),

    % Test decode with invalid percent encoding
    DecodedInvalid = uri:decode("hello%ZZ"),
    ?assertEqual(<<"hello%ZZ">>, DecodedInvalid).

test_encode_query() ->
    Params = [{name, "John Doe"}, {age, 30}, {city, "New York"}],
    QueryString = uri:encode_query(Params),

    % Should contain encoded parameters
    ?assert(binary:match(QueryString, <<"name=John%20Doe">>) =/= nomatch),
    ?assert(binary:match(QueryString, <<"age=30">>) =/= nomatch),
    ?assert(binary:match(QueryString, <<"city=New%20York">>) =/= nomatch),
    ?assert(binary:match(QueryString, <<"&">>) =/= nomatch).

test_decode_query() ->
    QueryString = "name=John%20Doe&age=30&city=New%20York",
    Params = uri:decode_query(QueryString),

    ?assertEqual(3, length(Params)),
    ?assert(lists:member({<<"name">>, <<"John Doe">>}, Params)),
    ?assert(lists:member({<<"age">>, <<"30">>}, Params)),
    ?assert(lists:member({<<"city">>, <<"New York">>}, Params)),

    % Test empty query
    ?assertEqual([], uri:decode_query("")),

    % Test query without values
    SimpleParams = uri:decode_query("flag1&flag2=value"),
    ?assert(lists:member({<<"flag1">>, <<>>}, SimpleParams)),
    ?assert(lists:member({<<"flag2">>, <<"value">>}, SimpleParams)).

test_merge() ->
    URI1 = #{scheme => <<"http">>, host => <<"example.com">>, port => 80},
    URI2 = #{scheme => <<"https">>, port => 443, path => <<"/api">>},

    Merged = uri:merge(URI1, URI2),

    ?assertEqual(<<"https">>, maps:get(scheme, Merged)), % URI2 takes precedence
    ?assertEqual(<<"example.com">>, maps:get(host, Merged)), % From URI1
    ?assertEqual(443, maps:get(port, Merged)), % URI2 takes precedence
    ?assertEqual(<<"/api">>, maps:get(path, Merged)). % From URI2

test_component_extractors() ->
    URI = #{
        scheme => <<"https">>,
        userinfo => <<"user:pass">>,
        host => <<"example.com">>,
        port => 8080,
        path => <<"/path">>,
        query => <<"q=v">>,
        fragment => <<"section">>
    },

    ?assertEqual(<<"https">>, uri:scheme(URI)),
    ?assertEqual(<<"user:pass">>, uri:userinfo(URI)),
    ?assertEqual(<<"example.com">>, uri:host(URI)),
    ?assertEqual(8080, uri:port(URI)),
    ?assertEqual(<<"/path">>, uri:path(URI)),
    ?assertEqual(<<"q=v">>, uri:query(URI)),
    ?assertEqual(<<"section">>, uri:fragment(URI)),

    % Test with undefined components
    EmptyURI = #{},
    ?assertEqual(undefined, uri:scheme(EmptyURI)),
    ?assertEqual(undefined, uri:host(EmptyURI)).

test_valid() ->
    % Valid URI map
    ValidURI = #{
        scheme => <<"https">>,
        host => <<"example.com">>,
        port => 80,
        path => <<"/path">>
    },
    ?assert(uri:valid(ValidURI)),

    % Valid URI string
    ?assert(uri:valid("https://example.com/path")),

    % Invalid URI map (wrong type for port)
    InvalidURI = #{
        scheme => <<"https">>,
        host => <<"example.com">>,
        port => "80" % Should be integer
    },
    ?assertNot(uri:valid(InvalidURI)),

    % Test with undefined values (should be valid)
    URIWithUndefined = #{
        scheme => <<"https">>,
        host => undefined,
        port => 80
    },
    ?assert(uri:valid(URIWithUndefined)).

test_edge_cases() ->
    % Test parsing URI with no scheme
    NoScheme = uri:parse("/path/only"),
    ?assertEqual(undefined, maps:get(scheme, NoScheme)),
    ?assertEqual(<<"/path/only">>, maps:get(path, NoScheme)),

    % Test parsing URI with fragment only
    FragmentOnly = uri:parse("#section"),
    ?assertEqual(undefined, maps:get(scheme, FragmentOnly)),
    FragmentPath = maps:get(path, FragmentOnly),
    ?assert(FragmentPath =:= undefined orelse FragmentPath =:= <<>>),
    ?assertEqual(<<"section">>, maps:get(fragment, FragmentOnly)),

    % Test parsing empty string
    Empty = uri:parse(""),
    ?assertEqual(undefined, maps:get(scheme, Empty)),
    ?assertEqual(<<>>, maps:get(path, Empty)),

    % Test to_string with minimal URI
    MinimalURI = #{scheme => undefined, host => undefined, path => <<"/test">>},
    MinimalString = uri:to_string(MinimalURI),
    ?assertEqual(<<"/test">>, MinimalString),

    % Test encode_query with empty list
    ?assertEqual(<<>>, uri:encode_query([])),

    % Test decode_query with malformed query
    MalformedParams = uri:decode_query("key1=value1&malformed&key2=value2"),
    ?assertEqual(3, length(MalformedParams)),
    ?assert(lists:member({<<"malformed">>, <<>>}, MalformedParams)).