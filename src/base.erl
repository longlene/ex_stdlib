%%% @doc
%%% Base encoding and decoding module, inspired by Elixir's Base module.
%%%
%%% This module provides functions for encoding and decoding data using
%%% the encodings of RFC 4648: base16 (hex), base32, base32hex, base64
%%% and URL-safe base64.
%%%
%%% Examples:
%%% ```
%%% <<"Zm9vYmFy">> = base:encode64(<<"foobar">>),
%%% <<"foobar">> = base:decode64(<<"Zm9vYmFy">>),
%%% {ok, <<"foob">>} = base:decode64(<<"Zm9vYg">>, #{padding => false}),
%%% <<"666f6f">> = base:encode16(<<"foo">>, #{'case' => lower}).
%%% '''
%%%
%%% == Options ==
%%%
%%% Options are given as a map or a property list:
%%% <ul>
%%% <li>`padding' - `true' (default) to add padding when encoding and
%%%     require it when decoding; `false' to omit it when encoding and
%%%     make it optional when decoding.</li>
%%% <li>`case' - `upper' (default for encoding), `lower', or `mixed'
%%%     (decoding only) for base16 and base32. `letter_case' is accepted
%%%     as an alias. Base16 and base32 decoding default to `mixed'.</li>
%%% <li>`ignore' - `whitespace' to ignore whitespace when decoding;
%%%     `none' (default) rejects it.</li>
%%% </ul>
%%%
%%% == Return values ==
%%%
%%% The one-argument decode functions return the decoded binary and raise
%%% `{invalid_baseNN, Reason}' on invalid input, like Elixir's `decodeNN!'.
%%% The two-argument versions return `{ok, Binary}' or `error'.
%%% @end
-module(base).

%% API - Base64
-export([encode64/1, encode64/2, decode64/1, decode64/2, valid64/1, valid64/2]).
-export([url_encode64/1, url_encode64/2, url_decode64/1, url_decode64/2,
         url_valid64/1, url_valid64/2]).

%% API - Base32
-export([encode32/1, encode32/2, decode32/1, decode32/2, valid32/1, valid32/2]).
-export([hex_encode32/1, hex_encode32/2, hex_decode32/1, hex_decode32/2,
         hex_valid32/1, hex_valid32/2]).

%% API - Base16
-export([encode16/1, encode16/2, decode16/1, decode16/2, valid16/1, valid16/2]).

%% Types
-type encode_case() :: upper | lower.
-type decode_case() :: upper | lower | mixed.
-type padding() :: boolean().
-type option() :: {padding, padding()}
                | {'case', decode_case()}
                | {letter_case, decode_case()}
                | {ignore, whitespace | none}.
-type options() :: #{padding => padding(),
                     'case' => decode_case(),
                     letter_case => decode_case(),
                     ignore => whitespace | none}
                 | [option()].
%% Kept for backwards compatibility.
-type decode_options() :: options().

-export_type([encode_case/0, decode_case/0, padding/0, option/0, options/0,
              decode_options/0]).

-define(B32, <<"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567">>).
-define(B32HEX, <<"0123456789ABCDEFGHIJKLMNOPQRSTUV">>).
-define(B64, <<"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/">>).
-define(B64URL, <<"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_">>).

%%%=============================================================================
%%% Base64
%%%=============================================================================

%%% @doc
%%% Encodes data using Base64, with padding.
%%% @end
-spec encode64(iodata()) -> binary().
encode64(Data) ->
    encode64(Data, #{}).

%%% @doc
%%% Encodes data using Base64. Accepts the `padding' option.
%%% @end
-spec encode64(iodata(), options()) -> binary().
encode64(Data, Opts) ->
    base64:encode(iolist_to_binary(Data), #{mode => standard, padding => padding(opts(Opts))}).

%%% @doc
%%% Decodes Base64 data, raising `{invalid_base64, Reason}' on invalid input.
%%% @end
-spec decode64(iodata()) -> binary().
decode64(Data) ->
    bang(decode(Data, #{}, ?B64, 6), invalid_base64).

%%% @doc
%%% Decodes Base64 data. Accepts the `padding' and `ignore' options.
%%% @end
-spec decode64(iodata(), options()) -> {ok, binary()} | error.
decode64(Data, Opts) ->
    decode(Data, opts(Opts), ?B64, 6).

%%% @doc
%%% Checks whether the data is valid Base64.
%%% @end
-spec valid64(iodata()) -> boolean().
valid64(Data) ->
    valid64(Data, #{}).

%%% @doc
%%% Checks whether the data is valid Base64, with the same options as decode64/2.
%%% @end
-spec valid64(iodata(), options()) -> boolean().
valid64(Data, Opts) ->
    decode64(Data, Opts) =/= error.

%%% @doc
%%% Encodes data using URL and filename safe Base64 (`-' and `_' instead of
%%% `+' and `/'), with padding. Pass `#{padding => false}' to omit it.
%%% @end
-spec url_encode64(iodata()) -> binary().
url_encode64(Data) ->
    url_encode64(Data, #{}).

%%% @doc
%%% Encodes data using URL-safe Base64. Accepts the `padding' option.
%%% @end
-spec url_encode64(iodata(), options()) -> binary().
url_encode64(Data, Opts) ->
    base64:encode(iolist_to_binary(Data), #{mode => urlsafe, padding => padding(opts(Opts))}).

%%% @doc
%%% Decodes URL-safe Base64 data, raising `{invalid_base64, Reason}' on
%%% invalid input.
%%% @end
-spec url_decode64(iodata()) -> binary().
url_decode64(Data) ->
    bang(decode(Data, #{}, ?B64URL, 6), invalid_base64).

%%% @doc
%%% Decodes URL-safe Base64 data. Accepts the `padding' and `ignore' options.
%%% @end
-spec url_decode64(iodata(), options()) -> {ok, binary()} | error.
url_decode64(Data, Opts) ->
    decode(Data, opts(Opts), ?B64URL, 6).

%%% @doc
%%% Checks whether the data is valid URL-safe Base64.
%%% @end
-spec url_valid64(iodata()) -> boolean().
url_valid64(Data) ->
    url_valid64(Data, #{}).

%%% @doc
%%% Checks whether the data is valid URL-safe Base64, with options.
%%% @end
-spec url_valid64(iodata(), options()) -> boolean().
url_valid64(Data, Opts) ->
    url_decode64(Data, Opts) =/= error.

%%%=============================================================================
%%% Base32
%%%=============================================================================

%%% @doc
%%% Encodes data using Base32 (A-Z, 2-7), with padding.
%%% @end
-spec encode32(iodata()) -> binary().
encode32(Data) ->
    encode32(Data, #{}).

%%% @doc
%%% Encodes data using Base32. Accepts the `padding' and `case' options.
%%% @end
-spec encode32(iodata(), options()) -> binary().
encode32(Data, Opts) ->
    encode(Data, opts(Opts), ?B32, 5).

%%% @doc
%%% Decodes Base32 data, raising `{invalid_base32, Reason}' on invalid input.
%%% @end
-spec decode32(iodata()) -> binary().
decode32(Data) ->
    bang(decode(Data, #{}, ?B32, 5), invalid_base32).

%%% @doc
%%% Decodes Base32 data. Accepts the `padding', `case' and `ignore' options.
%%% @end
-spec decode32(iodata(), options()) -> {ok, binary()} | error.
decode32(Data, Opts) ->
    decode(Data, opts(Opts), ?B32, 5).

%%% @doc
%%% Checks whether the data is valid Base32.
%%% @end
-spec valid32(iodata()) -> boolean().
valid32(Data) ->
    valid32(Data, #{}).

%%% @doc
%%% Checks whether the data is valid Base32, with options.
%%% @end
-spec valid32(iodata(), options()) -> boolean().
valid32(Data, Opts) ->
    decode32(Data, Opts) =/= error.

%%% @doc
%%% Encodes data using Base32 with the extended hex alphabet (0-9, A-V),
%%% with padding.
%%% @end
-spec hex_encode32(iodata()) -> binary().
hex_encode32(Data) ->
    hex_encode32(Data, #{}).

%%% @doc
%%% Encodes data using Base32 hex. Accepts the `padding' and `case' options.
%%% @end
-spec hex_encode32(iodata(), options()) -> binary().
hex_encode32(Data, Opts) ->
    encode(Data, opts(Opts), ?B32HEX, 5).

%%% @doc
%%% Decodes Base32 hex data, raising `{invalid_base32, Reason}' on invalid input.
%%% @end
-spec hex_decode32(iodata()) -> binary().
hex_decode32(Data) ->
    bang(decode(Data, #{}, ?B32HEX, 5), invalid_base32).

%%% @doc
%%% Decodes Base32 hex data. Accepts the `padding', `case' and `ignore' options.
%%% @end
-spec hex_decode32(iodata(), options()) -> {ok, binary()} | error.
hex_decode32(Data, Opts) ->
    decode(Data, opts(Opts), ?B32HEX, 5).

%%% @doc
%%% Checks whether the data is valid Base32 hex.
%%% @end
-spec hex_valid32(iodata()) -> boolean().
hex_valid32(Data) ->
    hex_valid32(Data, #{}).

%%% @doc
%%% Checks whether the data is valid Base32 hex, with options.
%%% @end
-spec hex_valid32(iodata(), options()) -> boolean().
hex_valid32(Data, Opts) ->
    hex_decode32(Data, Opts) =/= error.

%%%=============================================================================
%%% Base16
%%%=============================================================================

%%% @doc
%%% Encodes data using Base16 (hexadecimal), in uppercase.
%%% @end
-spec encode16(iodata()) -> binary().
encode16(Data) ->
    encode16(Data, #{}).

%%% @doc
%%% Encodes data using Base16. Accepts the `case' option.
%%% @end
-spec encode16(iodata(), options()) -> binary().
encode16(Data, Opts) ->
    case letter_case(opts(Opts), upper) of
        lower -> binary:encode_hex(iolist_to_binary(Data), lowercase);
        _ -> binary:encode_hex(iolist_to_binary(Data), uppercase)
    end.

%%% @doc
%%% Decodes Base16 data, accepting both cases. Raises
%%% `{invalid_base16, Reason}' on invalid input.
%%% @end
-spec decode16(iodata()) -> binary().
decode16(Data) ->
    bang(decode16(Data, #{}), invalid_base16).

%%% @doc
%%% Decodes Base16 data. Accepts the `case' (default `mixed') and `ignore'
%%% options.
%%% @end
-spec decode16(iodata(), options()) -> {ok, binary()} | error.
decode16(Data, Opts0) ->
    Opts = opts(Opts0),
    Bin = maybe_strip_whitespace(iolist_to_binary(Data), Opts),
    Case = letter_case(Opts, mixed),
    case byte_size(Bin) rem 2 =:= 0 andalso hex_case_ok(Bin, Case) of
        true -> {ok, binary:decode_hex(Bin)};
        false -> error
    end.

%%% @doc
%%% Checks whether the data is valid Base16.
%%% @end
-spec valid16(iodata()) -> boolean().
valid16(Data) ->
    valid16(Data, #{}).

%%% @doc
%%% Checks whether the data is valid Base16, with options.
%%% @end
-spec valid16(iodata(), options()) -> boolean().
valid16(Data, Opts) ->
    decode16(Data, Opts) =/= error.

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

opts(Opts) when is_map(Opts) -> Opts;
opts(Opts) when is_list(Opts) -> maps:from_list(proplists:unfold(Opts)).

padding(Opts) ->
    maps:get(padding, Opts, true).

letter_case(Opts, Default) ->
    maps:get('case', Opts, maps:get(letter_case, Opts, Default)).

bang({ok, Decoded}, _Tag) -> Decoded;
bang(error, Tag) -> error({Tag, invalid_input}).

maybe_strip_whitespace(Bin, #{ignore := whitespace}) ->
    << <<C>> || <<C>> <= Bin, not is_whitespace(C) >>;
maybe_strip_whitespace(Bin, _Opts) ->
    Bin.

is_whitespace(C) -> C =:= $\s orelse C =:= $\t orelse C =:= $\n orelse C =:= $\r.

hex_case_ok(Bin, Case) ->
    lists:all(fun(C) -> hex_char_ok(C, Case) end, binary_to_list(Bin)).

hex_char_ok(C, _) when C >= $0, C =< $9 -> true;
hex_char_ok(C, Case) when C >= $A, C =< $F -> Case =/= lower;
hex_char_ok(C, Case) when C >= $a, C =< $f -> Case =/= upper;
hex_char_ok(_, _) -> false.

%% Generic RFC 4648 encoder: Bits is 5 (base32) or 6 (base64).
encode(Data, Opts, Alphabet0, Bits) ->
    Alphabet = case letter_case(Opts, upper) of
        lower -> string:lowercase(Alphabet0);
        _ -> Alphabet0
    end,
    Bin = iolist_to_binary(Data),
    Tail = bit_size(Bin) rem Bits,
    Padded = case Tail of
        0 -> Bin;
        _ -> <<Bin/bitstring, 0:(Bits - Tail)>>
    end,
    Encoded = << <<(binary:at(Alphabet, I))>> || <<I:Bits>> <= Padded >>,
    case padding(Opts) of
        true -> pad(Encoded, block_chars(Bits));
        false -> Encoded
    end.

block_chars(5) -> 8;
block_chars(6) -> 4.

pad(Encoded, Block) ->
    case byte_size(Encoded) rem Block of
        0 -> Encoded;
        R -> <<Encoded/binary, (binary:copy(<<"=">>, Block - R))/binary>>
    end.

%% Generic RFC 4648 decoder.
decode(Data, Opts, Alphabet, Bits) ->
    try
        Bin = maybe_strip_whitespace(iolist_to_binary(Data), Opts),
        Block = block_chars(Bits),
        Body = strip_padding(Bin, Block, padding(Opts)),
        valid_length(byte_size(Body) rem Block, Bits) orelse throw(invalid),
        Lookup = lookup_fun(Alphabet, Bits, letter_case(Opts, mixed)),
        Values = << <<(Lookup(C)):Bits>> || <<C>> <= Body >>,
        Size = bit_size(Values) div 8 * 8,
        <<Decoded:Size/bitstring, _/bitstring>> = Values,
        {ok, Decoded}
    catch
        throw:invalid -> error;
        error:badarg -> error
    end.

%% With padding required, the input must be whole blocks; otherwise
%% trailing padding is optional.
strip_padding(Bin, Block, Required) ->
    Body = string:trim(Bin, trailing, "="),
    Pad = byte_size(Bin) - byte_size(Body),
    case Required of
        true when byte_size(Bin) rem Block =/= 0 -> throw(invalid);
        _ when Pad > 0, (byte_size(Body) + Pad) rem Block =/= 0 -> throw(invalid);
        _ when Pad >= Block -> throw(invalid);
        _ -> Body
    end.

%% Number of characters that can end the input (modulo the block size).
valid_length(R, 5) -> lists:member(R, [0, 2, 4, 5, 7]);
valid_length(R, 6) -> lists:member(R, [0, 2, 3]).

lookup_fun(Alphabet, 6, _Case) ->
    Map = alphabet_map(Alphabet),
    fun(C) -> lookup(C, Map) end;
lookup_fun(Alphabet, 5, Case) ->
    Upper = alphabet_map(Alphabet),
    Lower = alphabet_map(string:lowercase(Alphabet)),
    Map = case Case of
        upper -> Upper;
        lower -> Lower;
        mixed -> maps:merge(Upper, Lower)
    end,
    fun(C) -> lookup(C, Map) end.

alphabet_map(Alphabet) ->
    maps:from_list(lists:zip(binary_to_list(Alphabet), lists:seq(0, byte_size(Alphabet) - 1))).

lookup(C, Map) ->
    case Map of
        #{C := V} -> V;
        _ -> throw(invalid)
    end.
