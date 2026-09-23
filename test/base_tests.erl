%%% @doc
%%% Test suite for the base module.
%%% @end
-module(base_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

base_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_base64_encode_decode/0,
      fun test_base64_url_safe/0,
      fun test_base64_with_options/0,
      fun test_base32_encode_decode/0,
      fun test_base32_hex_encode_decode/0,
      fun test_base32_with_options/0,
      fun test_base16_encode_decode/0,
      fun test_base16_with_options/0,
      fun test_edge_cases/0,
      fun test_invalid_input/0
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

test_base64_encode_decode() ->
    TestData = <<"Hello, World!">>,

    % Test basic encode/decode
    Encoded = base:encode64(TestData),
    ?assertEqual(<<"SGVsbG8sIFdvcmxkIQ==">>, Encoded),

    Decoded = base:decode64(Encoded),
    ?assertEqual(TestData, Decoded),

    % Test with empty data
    ?assertEqual(<<>>, base:encode64(<<>>)),
    ?assertEqual(<<>>, base:decode64(<<>>)),

    % Test with different lengths
    ?assertEqual(<<"YQ==">>, base:encode64(<<"a">>)),
    ?assertEqual(<<"YWI=">>, base:encode64(<<"ab">>)),
    ?assertEqual(<<"YWJj">>, base:encode64(<<"abc">>)),

    ?assertEqual(<<"a">>, base:decode64(<<"YQ==">>)),
    ?assertEqual(<<"ab">>, base:decode64(<<"YWI=">>)),
    ?assertEqual(<<"abc">>, base:decode64(<<"YWJj">>)).

test_base64_url_safe() ->
    % Test data that will produce + and / in standard base64
    TestData = <<"?>?">>,

    UrlSafeEncoded = base:url_encode64(TestData),

    % URL-safe should not contain + or /
    ?assert(binary:match(UrlSafeEncoded, <<"+">> ) =:= nomatch),
    ?assert(binary:match(UrlSafeEncoded, <<"/">>) =:= nomatch),

    % Should decode correctly
    Decoded = base:url_decode64(UrlSafeEncoded),
    ?assertEqual(TestData, Decoded),

    % Test with padding removal
    TestData2 = <<"Sure.">>,
    UrlSafeEncoded2 = base:url_encode64(TestData2),
    ?assertEqual(<<"U3VyZS4=">>, UrlSafeEncoded2),
    ?assertEqual(<<"U3VyZS4">>, base:url_encode64(TestData2, #{padding => false})),
    ?assertEqual(<<"_3_-_A==">>, base:url_encode64(<<255, 127, 254, 252>>)),

    Decoded2 = base:url_decode64(UrlSafeEncoded2),
    ?assertEqual(TestData2, Decoded2).

test_base64_with_options() ->
    TestData = <<"Hello, World!">>,
    Encoded = base:encode64(TestData),

    % Test with valid options
    ?assertEqual({ok, TestData}, base:decode64(Encoded, #{})),

    % Test with whitespace
    EncodedWithSpaces = <<"SGVs bG8s IFdv cmxk IQ==">>,
    ?assertEqual({ok, TestData}, base:decode64(EncodedWithSpaces, #{ignore => whitespace})),
    ?assertEqual(error, base:decode64(EncodedWithSpaces, #{ignore => none})),

    % Test URL-safe with options
    UrlSafeEncoded = base:url_encode64(TestData),
    ?assertEqual({ok, TestData}, base:url_decode64(UrlSafeEncoded, #{})).

test_base32_encode_decode() ->
    TestData = <<"Hello, World!">>,

    % Test basic encode/decode
    Encoded = base:encode32(TestData),
    Decoded = base:decode32(Encoded),
    ?assertEqual(TestData, Decoded),

    % Test with known values
    ?assertEqual(<<"ME======">>, base:encode32(<<"a">>)),
    ?assertEqual(<<"MFRA====">>, base:encode32(<<"ab">>)),
    ?assertEqual(<<"MFRGG===">>, base:encode32(<<"abc">>)),

    ?assertEqual(<<"a">>, base:decode32(<<"ME======">>)),
    ?assertEqual(<<"ab">>, base:decode32(<<"MFRA====">>)),
    ?assertEqual(<<"abc">>, base:decode32(<<"MFRGG===">>)),

    % Test with empty data
    ?assertEqual(<<>>, base:encode32(<<>>)),
    ?assertEqual(<<>>, base:decode32(<<>>)).

test_base32_hex_encode_decode() ->
    TestData = <<"Hello, World!">>,

    % Test hex encoding/decoding
    Encoded = base:hex_encode32(TestData),
    Decoded = base:hex_decode32(Encoded),
    ?assertEqual(TestData, Decoded),

    % Test with known values (different alphabet)
    ?assertEqual(<<"C4======">>, base:hex_encode32(<<"a">>)),
    ?assertEqual(<<"C5H0====">>, base:hex_encode32(<<"ab">>)),
    ?assertEqual(<<"C5H66===">>, base:hex_encode32(<<"abc">>)),

    ?assertEqual(<<"a">>, base:hex_decode32(<<"C4======">>)),
    ?assertEqual(<<"ab">>, base:hex_decode32(<<"C5H0====">>)),
    ?assertEqual(<<"abc">>, base:hex_decode32(<<"C5H66===">>)).

test_base32_with_options() ->
    TestData = <<"Hello, World!">>,
    Encoded = base:encode32(TestData),

    % Test with valid options
    ?assertEqual({ok, TestData}, base:decode32(Encoded, #{})),

    % Test with whitespace - insert space directly
    SimpleData = <<"Hello">>,
    SimpleEncoded = base:encode32(SimpleData),
    EncodedWithSpaces = <<(binary:part(SimpleEncoded, 0, 4))/binary, " ", (binary:part(SimpleEncoded, 4, byte_size(SimpleEncoded) - 4))/binary>>,
    ?assertEqual({ok, SimpleData}, base:decode32(EncodedWithSpaces, #{ignore => whitespace})),
    ?assertEqual(error, base:decode32(EncodedWithSpaces, #{ignore => none})),

    % Test hex variant with options
    HexEncoded = base:hex_encode32(TestData),
    ?assertEqual({ok, TestData}, base:hex_decode32(HexEncoded, #{})).

test_base16_encode_decode() ->
    TestData = <<"Hello, World!">>,

    % Test basic encode/decode
    Encoded = base:encode16(TestData),
    Decoded = base:decode16(Encoded),
    ?assertEqual(TestData, Decoded),

    % Test with known values
    ?assertEqual(<<"48656C6C6F2C20576F726C6421">>, base:encode16(TestData)),
    ?assertEqual(<<"61">>, base:encode16(<<"a">>)),
    ?assertEqual(<<"6162">>, base:encode16(<<"ab">>)),

    ?assertEqual(<<"a">>, base:decode16(<<"61">>)),
    ?assertEqual(<<"ab">>, base:decode16(<<"6162">>)),

    % Test with lowercase
    ?assertEqual(TestData, base:decode16(<<"48656c6c6f2c20576f726c6421">>)),

    % Test with empty data
    ?assertEqual(<<>>, base:encode16(<<>>)),
    ?assertEqual(<<>>, base:decode16(<<>>)).

test_base16_with_options() ->
    TestData = <<"Hello">>,
    Encoded = base:encode16(TestData), % Uppercase by default

    % Test with valid options
    ?assertEqual({ok, TestData}, base:decode16(Encoded, #{})),

    % Test with whitespace
    EncodedWithSpaces = <<"48 65 6C 6C 6F">>,
    ?assertEqual({ok, TestData}, base:decode16(EncodedWithSpaces, #{ignore => whitespace})),
    ?assertEqual(error, base:decode16(EncodedWithSpaces, #{ignore => none})),

    % Test case validation
    UpperEncoded = <<"48656C6C6F">>,
    LowerEncoded = <<"48656c6c6f">>,
    MixedEncoded = <<"48656C6c6F">>,

    ?assertEqual({ok, TestData}, base:decode16(UpperEncoded, #{letter_case => upper})),
    ?assertEqual({ok, TestData}, base:decode16(LowerEncoded, #{letter_case => lower})),
    ?assertEqual({ok, TestData}, base:decode16(MixedEncoded, #{letter_case => mixed})),

    ?assertEqual(error, base:decode16(LowerEncoded, #{letter_case => upper})),
    ?assertEqual(error, base:decode16(UpperEncoded, #{letter_case => lower})).

test_edge_cases() ->
    % Test with binary data
    BinaryData = <<0, 1, 2, 3, 255, 254, 253>>,

    % All encodings should handle binary data
    ?assertEqual(BinaryData, base:decode64(base:encode64(BinaryData))),
    ?assertEqual(BinaryData, base:url_decode64(base:url_encode64(BinaryData))),
    ?assertEqual(BinaryData, base:decode32(base:encode32(BinaryData))),
    ?assertEqual(BinaryData, base:hex_decode32(base:hex_encode32(BinaryData))),
    ?assertEqual(BinaryData, base:decode16(base:encode16(BinaryData))),

    % Test with very large data
    LargeData = binary:copy(<<"Hello, World!">>, 1000),
    ?assertEqual(LargeData, base:decode64(base:encode64(LargeData))),

    % Test with single byte
    SingleByte = <<42>>,
    ?assertEqual(SingleByte, base:decode64(base:encode64(SingleByte))),
    ?assertEqual(SingleByte, base:decode32(base:encode32(SingleByte))),
    ?assertEqual(SingleByte, base:decode16(base:encode16(SingleByte))).

test_invalid_input() ->
    % Test invalid base64
    ?assertError({invalid_base64, _}, base:decode64(<<"Invalid base64!">>)),
    ?assertEqual(error, base:decode64(<<"Invalid base64!">>, #{})),

    % Test invalid URL-safe base64
    ?assertError({invalid_base64, _}, base:url_decode64(<<"Invalid!">>)),
    ?assertEqual(error, base:url_decode64(<<"Invalid!">>, #{})),

    % Test invalid base32
    ?assertError({invalid_base32, _}, base:decode32(<<"Invalid base32!">>)),
    ?assertEqual(error, base:decode32(<<"Invalid base32!">>, #{})),

    % Test invalid hex base32
    ?assertError({invalid_base32, _}, base:hex_decode32(<<"Invalid!">>)),
    ?assertEqual(error, base:hex_decode32(<<"Invalid!">>, #{})),

    % Test invalid base16
    ?assertError({invalid_base16, _}, base:decode16(<<"Invalid hex!">>)),
    ?assertEqual(error, base:decode16(<<"Invalid hex!">>, #{})),

    % Test odd-length hex
    ?assertError({invalid_base16, _}, base:decode16(<<"ABC">>)), % Odd length
    ?assertEqual(error, base:decode16(<<"ABC">>, #{})).

options_test_() ->
    [?_assertEqual({ok, <<"foob">>}, base:decode64(<<"Zm9vYg">>, #{padding => false})),
     ?_assertEqual({ok, <<"foob">>}, base:decode64(<<"Zm9vYg==">>, [{padding, false}])),
     ?_assertEqual(error, base:decode64(<<"Zm9vYg">>, #{})),
     ?_assertEqual(error, base:decode64(<<"Zm9vYg=">>, #{})),
     ?_assertEqual(error, base:decode64(<<"Zm9vYg=">>, #{padding => false})),
     ?_assertEqual(error, base:decode64(<<"Zm9vY">>, #{padding => false})),
     ?_assertEqual(error, base:decode64(<<"YWJj====">>, #{})),
     ?_assertEqual(<<"Zm9vYg">>, base:encode64(<<"foob">>, [{padding, false}])),
     ?_assertEqual({ok, <<255, 127, 254, 252>>}, base:url_decode64(<<"_3_-_A">>, #{padding => false})),
     ?_assertEqual(<<"666f6f">>, base:encode16(<<"foo">>, #{'case' => lower})),
     ?_assertEqual(<<"mzxw6===">>, base:encode32(<<"foo">>, #{'case' => lower})),
     ?_assertEqual(<<"MZXW6">>, base:encode32(<<"foo">>, #{padding => false})),
     ?_assertEqual({ok, <<"foo">>}, base:decode32(<<"mzxw6===">>, #{'case' => lower})),
     ?_assertEqual(error, base:decode32(<<"mzxw6===">>, #{'case' => upper})),
     ?_assertEqual({ok, <<"foo">>}, base:decode32(<<"MZXW6">>, #{padding => false})),
     ?_assertEqual(error, base:decode32(<<"MZXW6">>, #{})),
     ?_assertEqual(error, base:decode32(<<"ME=====">>, #{})),
     ?_assertEqual(error, base:decode32(<<"M=E=====">>, #{})),
     ?_assertEqual(<<"cpnmu===">>, base:hex_encode32(<<"foo">>, #{'case' => lower})),
     ?_assertEqual({ok, <<"foo">>}, base:hex_decode32(<<"cpnmu">>, #{'case' => lower, padding => false}))].

rfc4648_vectors_test_() ->
    Vectors = [{<<>>, <<>>, <<>>, <<>>, <<>>},
               {<<"f">>, <<"66">>, <<"MY======">>, <<"CO======">>, <<"Zg==">>},
               {<<"fo">>, <<"666F">>, <<"MZXQ====">>, <<"CPNG====">>, <<"Zm8=">>},
               {<<"foo">>, <<"666F6F">>, <<"MZXW6===">>, <<"CPNMU===">>, <<"Zm9v">>},
               {<<"foob">>, <<"666F6F62">>, <<"MZXW6YQ=">>, <<"CPNMUOG=">>, <<"Zm9vYg==">>},
               {<<"fooba">>, <<"666F6F6261">>, <<"MZXW6YTB">>, <<"CPNMUOJ1">>, <<"Zm9vYmE=">>},
               {<<"foobar">>, <<"666F6F626172">>, <<"MZXW6YTBOI======">>, <<"CPNMUOJ1E8======">>,
                <<"Zm9vYmFy">>}],
    lists:append(
      [[?_assertEqual(B16, base:encode16(D)), ?_assertEqual(D, base:decode16(B16)),
        ?_assertEqual(B32, base:encode32(D)), ?_assertEqual(D, base:decode32(B32)),
        ?_assertEqual(B32H, base:hex_encode32(D)), ?_assertEqual(D, base:hex_decode32(B32H)),
        ?_assertEqual(B64, base:encode64(D)), ?_assertEqual(D, base:decode64(B64))]
       || {D, B16, B32, B32H, B64} <- Vectors]).

valid_test_() ->
    [?_assert(base:valid16(<<"666F6F">>)),
     ?_assertNot(base:valid16(<<"666f6f">>, #{'case' => upper})),
     ?_assertNot(base:valid16(<<"ABC">>)),
     ?_assert(base:valid32(<<"MZXW6===">>)),
     ?_assertNot(base:valid32(<<"MZXW6">>)),
     ?_assert(base:valid32(<<"MZXW6">>, [{padding, false}])),
     ?_assert(base:hex_valid32(<<"CPNMU===">>)),
     ?_assert(base:valid64(<<"Zm9v">>)),
     ?_assertNot(base:valid64(<<"Zm9v!">>)),
     ?_assert(base:valid64(<<"Zm 9v">>, #{ignore => whitespace})),
     ?_assert(base:url_valid64(<<"_3_-_A==">>)),
     ?_assertNot(base:url_valid64(<<"/3/+/A==">>))].
