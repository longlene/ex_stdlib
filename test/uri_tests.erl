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
      fun test_edge_cases/0,
      fun test_parse_details/0,
      fun test_new_strict/0,
      fun test_to_string_details/0,
      fun test_percent_encoding/0,
      fun test_www_form/0,
      fun test_query_encodings/0,
      fun test_char_predicates/0,
      fun test_default_port/0,
      fun test_merge_rfc3986/0,
      fun test_append_query/0,
      fun test_append_path/0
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
    ?assertEqual(443, maps:get(port, URI)),
    ?assertEqual(undefined, maps:get(path, URI)),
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
    ?assertEqual(<<"name=John+Doe&age=30&city=New+York">>, QueryString).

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
    Base = #{scheme => <<"http">>, host => <<"example.com">>, port => 80},
    Merged = uri:merge(Base, <<"/api?x=1">>),
    ?assertEqual(<<"http://example.com/api?x=1">>, uri:to_string(Merged)),
    ?assertEqual(<<"http://google.com">>,
                 uri:to_string(uri:merge("http://example.com", "http://google.com"))),
    %% base with empty path (Elixir #15179)
    ?assertEqual(<<"http://x.com/a/b">>, uri:to_string(uri:merge("http://x.com", "a/b"))),
    ?assertEqual(Merged, uri:resolve(Base, <<"/api?x=1">>)),
    ?assertError({badarg, _}, uri:merge("/relative", "a")).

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
    ?assertEqual(undefined, maps:get(path, Empty)),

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
test_parse_details() ->
    %% A colon in the path is not a scheme
    ?assertMatch(#{scheme := undefined, path := <<"/a:b">>}, uri:parse("/a:b")),
    ?assertMatch(#{scheme := <<"http">>, host := <<"Example.com">>},
                 uri:parse("HTTP://Example.com")),
    ?assertMatch(#{host := <<"::1">>, port := 8080, path := <<"/x">>},
                 uri:parse("http://[::1]:8080/x")),
    ?assertMatch(#{scheme := <<"mailto">>, host := undefined, path := <<"user@example.com">>},
                 uri:parse("mailto:user@example.com")),
    ?assertMatch(#{query := <<>>, fragment := <<>>}, uri:parse("http://a/?#")),
    ?assertMatch(#{port := undefined}, uri:parse("foo://bar")),
    ?assertEqual(uri:parse("http://a/b"), uri:parse(<<"http://a/b">>)).

test_new_strict() ->
    ?assertMatch({ok, #{scheme := <<"https">>, host := <<"elixir-lang.org">>,
                        port := 443, path := <<"/">>}},
                 uri:new(<<"https://elixir-lang.org/">>)),
    ?assertMatch({ok, #{path := undefined}}, uri:new("https://elixir-lang.org")),
    ?assertEqual({error, <<">">>}, uri:new(<<"/invalid_greater_than_in_path/>">>)).

test_to_string_details() ->
    ?assertEqual(<<"http://example.com/">>, uri:to_string(uri:parse("http://example.com:80/"))),
    ?assertEqual(<<"http://example.com:8080/">>, uri:to_string(uri:parse("http://example.com:8080/"))),
    ?assertEqual(<<"http://[::1]:4000">>, uri:to_string(uri:parse("http://[::1]:4000"))),
    ?assertEqual(<<"foo://bar.baz">>, uri:to_string(uri:parse("foo://bar.baz"))),
    ?assertError({badarg, _}, uri:to_string(#{host => <<"a">>, path => <<"relative">>})).

test_percent_encoding() ->
    ?assertEqual(<<"%0A">>, uri:encode(<<"\n">>, path)),
    ?assertEqual(<<"ftp://s-ite.tld/?value=put%20it+%D0%B9">>,
                 uri:encode(<<"ftp://s-ite.tld/?value=put it+"/utf8, 16#439/utf8>>)),
    ?assertEqual(<<"a str%69ng">>, uri:encode(<<"a string">>, fun(C) -> C =/= $i end)),
    ?assertEqual(<<"https://elixir-lang.org">>, uri:decode(<<"https%3A%2F%2Felixir-lang.org">>)),
    ?assertEqual(<<"a%">>, uri:decode(<<"a%">>)).

test_www_form() ->
    ?assertEqual(<<"put%3A+it%2B%D0%B9">>, uri:encode_www_form(<<"put: it+"/utf8, 16#439/utf8>>)),
    ?assertEqual(<<"<all in/">>, uri:decode_www_form(<<"%3Call+in%2F">>)).

test_query_encodings() ->
    ?assertEqual(<<"a=b+c">>, uri:encode_query([{a, "b c"}])),
    ?assertEqual(<<"a=b%20c">>, uri:encode_query([{a, "b c"}], rfc3986)),
    ?assertEqual(<<"k=v">>, uri:encode_query(#{k => v})),
    ?assertEqual([{<<"a">>, <<"b c">>}], uri:decode_query("a=b+c")),
    ?assertEqual([{<<"a">>, <<"b+c">>}], uri:decode_query("a=b+c", rfc3986)),
    ?assertEqual([{<<"a">>, <<"1">>}, {<<"a">>, <<"2">>}], uri:decode_query("a=1&a=2")).

test_char_predicates() ->
    ?assert(uri:char_reserved($+)),
    ?assertNot(uri:char_reserved($a)),
    ?assert(uri:char_unreserved($_)),
    ?assertNot(uri:char_unreserved($/)),
    ?assertNot(uri:char_unescaped(${)),
    ?assert(uri:char_unescaped($/)).

test_default_port() ->
    ?assertEqual(21, uri:default_port(<<"ftp">>)),
    ?assertEqual(undefined, uri:default_port(<<"ponzi">>)),
    ok = uri:default_port(<<"ponzi">>, 4000),
    ?assertEqual(4000, uri:default_port(<<"ponzi">>)),
    ?assertMatch(#{port := 4000}, uri:parse("ponzi://x")),
    persistent_term:erase({uri, default_port, <<"ponzi">>}).

%% RFC 3986, section 5.4
test_merge_rfc3986() ->
    Base = "http://a/b/c/d;p?q",
    Cases = [{"g:h", "g:h"}, {"g", "http://a/b/c/g"}, {"./g", "http://a/b/c/g"},
             {"g/", "http://a/b/c/g/"}, {"/g", "http://a/g"}, {"//g", "http://g"},
             {"?y", "http://a/b/c/d;p?y"}, {"g?y", "http://a/b/c/g?y"},
             {"#s", "http://a/b/c/d;p?q#s"}, {"g#s", "http://a/b/c/g#s"},
             {"g?y#s", "http://a/b/c/g?y#s"}, {";x", "http://a/b/c/;x"},
             {"g;x", "http://a/b/c/g;x"}, {"g;x?y#s", "http://a/b/c/g;x?y#s"},
             {"", "http://a/b/c/d;p?q"}, {".", "http://a/b/c/"}, {"./", "http://a/b/c/"},
             {"..", "http://a/b/"}, {"../", "http://a/b/"}, {"../g", "http://a/b/g"},
             {"../..", "http://a/"}, {"../../", "http://a/"}, {"../../g", "http://a/g"},
             {"../../../g", "http://a/g"}, {"../../../../g", "http://a/g"},
             {"/./g", "http://a/g"}, {"/../g", "http://a/g"}, {"g.", "http://a/b/c/g."},
             {".g", "http://a/b/c/.g"}, {"g..", "http://a/b/c/g.."}, {"..g", "http://a/b/c/..g"},
             {"./../g", "http://a/b/g"}, {"./g/.", "http://a/b/c/g/"},
             {"g/./h", "http://a/b/c/g/h"}, {"g/../h", "http://a/b/c/h"},
             {"g;x=1/./y", "http://a/b/c/g;x=1/y"}, {"g;x=1/../y", "http://a/b/c/y"}],
    [?assertEqual({Rel, list_to_binary(Expected)}, {Rel, uri:to_string(uri:merge(Base, Rel))})
     || {Rel, Expected} <- Cases].

test_append_query() ->
    ?assertEqual(<<"http://example.com/?x=1">>,
                 uri:to_string(uri:append_query(uri:parse("http://example.com/"), "x=1"))),
    ?assertEqual(<<"http://example.com/?x=1&y=2">>,
                 uri:to_string(uri:append_query(uri:parse("http://example.com/?x=1"), "y=2"))),
    ?assertEqual(<<"http://example.com/?x=1&y=2">>,
                 uri:to_string(uri:append_query(uri:parse("http://example.com/?x=1&"), "y=2"))).

test_append_path() ->
    ?assertEqual(<<"http://example.com/foo/my-path?x=1">>,
                 uri:to_string(uri:append_path(uri:parse("http://example.com/foo/?x=1"), "/my-path"))),
    ?assertEqual(<<"http://example.com/my-path">>,
                 uri:to_string(uri:append_path(uri:parse("http://example.com"), "/my-path"))),
    ?assertError({badarg, _}, uri:append_path(uri:parse("http://example.com"), "my-path")),
    ?assertError({badarg, _}, uri:append_path(uri:parse("http://example.com"), "//x")).
