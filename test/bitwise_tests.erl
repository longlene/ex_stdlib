%%% @doc
%%% Test suite for the bitwise module.
%%% @end
-module(bitwise_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

bitwise_test_() ->
    [
     fun test_basic_operations/0,
     fun test_bnot/0,
     fun test_band/0,
     fun test_bor/0,
     fun test_bxor/0,
     fun test_bsl/0,
     fun test_bsr/0,
     fun test_count_ones/0,
     fun test_count_zeros/0,
     fun test_count_leading_zeros/0,
     fun test_count_trailing_zeros/0,
     fun test_bit_manipulation/0,
     fun test_rotation/0,
     fun test_error_handling/0
    ].

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_basic_operations() ->
    % Test that all basic operations work like Elixir examples
    ?assertEqual(-3, bitwise:bit_not(2)),
    ?assertEqual(1, bitwise:bit_and(9, 3)),
    ?assertEqual(11, bitwise:bit_or(9, 3)),
    ?assertEqual(10, bitwise:bit_xor(9, 3)),
    ?assertEqual(4, bitwise:bit_shift_left(1, 2)),
    ?assertEqual(0, bitwise:bit_shift_right(1, 2)).

test_bnot() ->
    % Test bitwise NOT operation
    ?assertEqual(-1, bitwise:bit_not(0)),
    ?assertEqual(-3, bitwise:bit_not(2)),
    ?assertEqual(2, bitwise:bit_not(-3)),
    ?assertEqual(0, bitwise:bit_not(-1)),

    % Test with larger numbers
    ?assertEqual(-256, bitwise:bit_not(255)),
    ?assertEqual(255, bitwise:bit_not(-256)),

    % Test error handling
    ?assertError(badarg, bitwise:bit_not(3.14)),
    ?assertError(badarg, bitwise:bit_not(atom)),
    ?assertError(badarg, bitwise:bit_not("string")).

test_band() ->
    % Test bitwise AND operation
    ?assertEqual(1, bitwise:bit_and(9, 3)),    % 1001 & 0011 = 0001
    ?assertEqual(0, bitwise:bit_and(5, 2)),    % 0101 & 0010 = 0000
    ?assertEqual(8, bitwise:bit_and(12, 8)),   % 1100 & 1000 = 1000
    ?assertEqual(0, bitwise:bit_and(0, 15)),   % 0000 & 1111 = 0000
    ?assertEqual(15, bitwise:bit_and(15, 15)), % 1111 & 1111 = 1111

    % Test with negative numbers
    ?assertEqual(12, bitwise:bit_and(-4, 12)),  % Two's complement AND

    % Test error handling
    ?assertError(badarg, bitwise:bit_and(1, 3.14)),
    ?assertError(badarg, bitwise:bit_and(atom, 5)),
    ?assertError(badarg, bitwise:bit_and(1, "string")).

test_bor() ->
    % Test bitwise OR operation
    ?assertEqual(11, bitwise:bit_or(9, 3)),    % 1001 | 0011 = 1011
    ?assertEqual(7, bitwise:bit_or(5, 2)),     % 0101 | 0010 = 0111
    ?assertEqual(12, bitwise:bit_or(4, 8)),    % 0100 | 1000 = 1100
    ?assertEqual(15, bitwise:bit_or(0, 15)),   % 0000 | 1111 = 1111
    ?assertEqual(15, bitwise:bit_or(15, 15)),  % 1111 | 1111 = 1111

    % Test with negative numbers
    ?assertEqual(-4, bitwise:bit_or(-12, -4)),

    % Test error handling
    ?assertError(badarg, bitwise:bit_or(1, 3.14)),
    ?assertError(badarg, bitwise:bit_or(atom, 5)).

test_bxor() ->
    % Test bitwise XOR operation
    ?assertEqual(10, bitwise:bit_xor(9, 3)),   % 1001 ^ 0011 = 1010
    ?assertEqual(7, bitwise:bit_xor(5, 2)),    % 0101 ^ 0010 = 0111
    ?assertEqual(12, bitwise:bit_xor(4, 8)),   % 0100 ^ 1000 = 1100
    ?assertEqual(15, bitwise:bit_xor(0, 15)),  % 0000 ^ 1111 = 1111
    ?assertEqual(0, bitwise:bit_xor(15, 15)),  % 1111 ^ 1111 = 0000

    % Test XOR properties
    ?assertEqual(5, bitwise:bit_xor(5, 0)),    % a ^ 0 = a
    ?assertEqual(0, bitwise:bit_xor(5, 5)),    % a ^ a = 0
    ?assertEqual(5, bitwise:bit_xor(bitwise:bit_xor(5, 3), 3)), % (a ^ b) ^ b = a

    % Test error handling
    ?assertError(badarg, bitwise:bit_xor(1, 3.14)),
    ?assertError(badarg, bitwise:bit_xor(atom, 5)).

test_bsl() ->
    % Test left shift operation
    ?assertEqual(4, bitwise:bit_shift_left(1, 2)),     % 0001 << 2 = 0100
    ?assertEqual(8, bitwise:bit_shift_left(1, 3)),     % 0001 << 3 = 1000
    ?assertEqual(24, bitwise:bit_shift_left(3, 3)),    % 0011 << 3 = 11000
    ?assertEqual(0, bitwise:bit_shift_left(0, 5)),     % 0000 << 5 = 0000

    % Test negative shift (right shift)
    ?assertEqual(0, bitwise:bit_shift_left(1, -2)),    % 0001 >> 2 = 0000
    ?assertEqual(2, bitwise:bit_shift_left(8, -2)),    % 1000 >> 2 = 0010

    % Test with negative numbers
    ?assertEqual(-4, bitwise:bit_shift_left(-1, 2)),   % Arithmetic shift preserves sign
    ?assertEqual(-1, bitwise:bit_shift_left(-1, -2)),

    % Test edge cases
    ?assertEqual(1, bitwise:bit_shift_left(1, 0)),     % No shift
    ?assertEqual(2, bitwise:bit_shift_left(1, 1)),     % Single shift

    % Test error handling
    ?assertError(badarg, bitwise:bit_shift_left(1, 3.14)),
    ?assertError(badarg, bitwise:bit_shift_left(atom, 5)).

test_bsr() ->
    % Test right shift operation
    ?assertEqual(0, bitwise:bit_shift_right(1, 2)),     % 0001 >> 2 = 0000
    ?assertEqual(2, bitwise:bit_shift_right(8, 2)),     % 1000 >> 2 = 0010
    ?assertEqual(1, bitwise:bit_shift_right(7, 2)),     % 0111 >> 2 = 0001
    ?assertEqual(0, bitwise:bit_shift_right(0, 5)),     % 0000 >> 5 = 0000

    % Test negative shift (left shift)
    ?assertEqual(4, bitwise:bit_shift_right(1, -2)),    % 0001 << 2 = 0100
    ?assertEqual(32, bitwise:bit_shift_right(8, -2)),   % 1000 << 2 = 100000

    % Test with negative numbers
    ?assertEqual(-1, bitwise:bit_shift_right(-1, 2)),   % Arithmetic shift preserves sign
    ?assertEqual(-4, bitwise:bit_shift_right(-1, -2)),

    % Test edge cases
    ?assertEqual(8, bitwise:bit_shift_right(8, 0)),     % No shift
    ?assertEqual(4, bitwise:bit_shift_right(8, 1)),     % Single shift

    % Test error handling
    ?assertError(badarg, bitwise:bit_shift_right(1, 3.14)),
    ?assertError(badarg, bitwise:bit_shift_right(atom, 5)).

test_count_ones() ->
    % Test counting set bits
    ?assertEqual(0, bitwise:count_ones(0)),     % 0000 has 0 ones
    ?assertEqual(1, bitwise:count_ones(1)),     % 0001 has 1 one
    ?assertEqual(2, bitwise:count_ones(3)),     % 0011 has 2 ones
    ?assertEqual(4, bitwise:count_ones(15)),    % 1111 has 4 ones
    ?assertEqual(3, bitwise:count_ones(7)),     % 0111 has 3 ones
    ?assertEqual(1, bitwise:count_ones(8)),     % 1000 has 1 one

    % Test with larger numbers
    ?assertEqual(8, bitwise:count_ones(255)),   % 11111111 has 8 ones
    ?assertEqual(4, bitwise:count_ones(51)),    % 00110011 has 4 ones

    % Test with negative numbers (simplified approach)
    ?assertEqual(1, bitwise:count_ones(-1)),    % Special case for -1

    % Test error handling
    ?assertError(badarg, bitwise:count_ones(3.14)),
    ?assertError(badarg, bitwise:count_ones(atom)).

test_count_zeros() ->
    % Test counting zero bits (in 32-bit representation)
    ?assertEqual(32, bitwise:count_zeros(0)),       % All zeros
    ?assertEqual(31, bitwise:count_zeros(1)),       % 31 zeros, 1 one
    ?assertEqual(30, bitwise:count_zeros(3)),       % 30 zeros, 2 ones
    ?assertEqual(28, bitwise:count_zeros(15)),      % 28 zeros, 4 ones

    % Test with larger numbers
    ?assertEqual(24, bitwise:count_zeros(255)),     % 24 zeros, 8 ones

    % Test error handling
    ?assertError(badarg, bitwise:count_zeros(3.14)),
    ?assertError(badarg, bitwise:count_zeros(atom)).

test_count_leading_zeros() ->
    % Test counting leading zero bits
    ?assertEqual(32, bitwise:count_leading_zeros(0)),   % All zeros
    ?assertEqual(31, bitwise:count_leading_zeros(1)),   % 31 leading zeros
    ?assertEqual(28, bitwise:count_leading_zeros(15)),  % 28 leading zeros (1111)
    ?assertEqual(24, bitwise:count_leading_zeros(255)), % 24 leading zeros

    % Test with powers of 2
    ?assertEqual(30, bitwise:count_leading_zeros(2)),   % 30 leading zeros (10)
    ?assertEqual(29, bitwise:count_leading_zeros(4)),   % 29 leading zeros (100)
    ?assertEqual(28, bitwise:count_leading_zeros(8)),   % 28 leading zeros (1000)

    % Test with negative numbers (no leading zeros in two's complement)
    ?assertEqual(0, bitwise:count_leading_zeros(-1)),
    ?assertEqual(0, bitwise:count_leading_zeros(-5)),

    % Test error handling
    ?assertError(badarg, bitwise:count_leading_zeros(3.14)),
    ?assertError(badarg, bitwise:count_leading_zeros(atom)).

test_count_trailing_zeros() ->
    % Test counting trailing zero bits
    ?assertEqual(32, bitwise:count_trailing_zeros(0)),  % All zeros
    ?assertEqual(0, bitwise:count_trailing_zeros(1)),   % No trailing zeros (1)
    ?assertEqual(0, bitwise:count_trailing_zeros(3)),   % No trailing zeros (11)
    ?assertEqual(0, bitwise:count_trailing_zeros(15)),  % No trailing zeros (1111)

    % Test with numbers that have trailing zeros
    ?assertEqual(1, bitwise:count_trailing_zeros(2)),   % 1 trailing zero (10)
    ?assertEqual(2, bitwise:count_trailing_zeros(4)),   % 2 trailing zeros (100)
    ?assertEqual(3, bitwise:count_trailing_zeros(8)),   % 3 trailing zeros (1000)
    ?assertEqual(2, bitwise:count_trailing_zeros(12)),  % 2 trailing zeros (1100)

    % Test with larger numbers
    ?assertEqual(4, bitwise:count_trailing_zeros(16)),  % 4 trailing zeros (10000)

    % Test error handling
    ?assertError(badarg, bitwise:count_trailing_zeros(3.14)),
    ?assertError(badarg, bitwise:count_trailing_zeros(atom)).

test_bit_manipulation() ->
    % Test set_bit
    ?assertEqual(9, bitwise:set_bit(8, 0)),     % 1000 -> 1001
    ?assertEqual(12, bitwise:set_bit(8, 2)),    % 1000 -> 1100
    ?assertEqual(8, bitwise:set_bit(8, 3)),     % 1000 -> 1000 (already set)
    ?assertEqual(1, bitwise:set_bit(0, 0)),     % 0000 -> 0001

    % Test clear_bit
    ?assertEqual(8, bitwise:clear_bit(9, 0)),   % 1001 -> 1000
    ?assertEqual(8, bitwise:clear_bit(12, 2)),  % 1100 -> 1000
    ?assertEqual(8, bitwise:clear_bit(8, 0)),   % 1000 -> 1000 (already clear)
    ?assertEqual(0, bitwise:clear_bit(1, 0)),   % 0001 -> 0000

    % Test toggle_bit
    ?assertEqual(9, bitwise:toggle_bit(8, 0)),  % 1000 -> 1001
    ?assertEqual(8, bitwise:toggle_bit(12, 2)), % 1100 -> 1000
    ?assertEqual(0, bitwise:toggle_bit(8, 3)),  % 1000 -> 0000
    ?assertEqual(1, bitwise:toggle_bit(0, 0)),  % 0000 -> 0001

    % Test test_bit
    ?assertEqual(false, bitwise:test_bit(8, 0)), % 1000 bit 0 is 0
    ?assertEqual(true, bitwise:test_bit(9, 0)),  % 1001 bit 0 is 1
    ?assertEqual(true, bitwise:test_bit(8, 3)),  % 1000 bit 3 is 1
    ?assertEqual(false, bitwise:test_bit(8, 2)), % 1000 bit 2 is 0

    % Test with higher bit positions
    ?assertEqual(1024, bitwise:set_bit(0, 10)),  % Set bit 10
    ?assertEqual(true, bitwise:test_bit(1024, 10)),
    ?assertEqual(false, bitwise:test_bit(1024, 9)),

    % Test error handling
    ?assertError(badarg, bitwise:set_bit(8, -1)),
    ?assertError(badarg, bitwise:clear_bit(atom, 0)),
    ?assertError(badarg, bitwise:toggle_bit(8, 3.14)),
    ?assertError(badarg, bitwise:test_bit("string", 0)).

test_rotation() ->
    % Test rotate_left
    ?assertEqual(6, bitwise:rotate_left(3, 1)),     % 0011 -> 0110
    ?assertEqual(12, bitwise:rotate_left(3, 2)),    % 0011 -> 1100
    ?assertEqual(24, bitwise:rotate_left(3, 3)),    % 0011 -> 11000 (within 32-bit)

    % Test full rotation (32 positions should return to original)
    ?assertEqual(3, bitwise:rotate_left(3, 32)),
    ?assertEqual(3, bitwise:rotate_left(3, 0)),     % No rotation

    % Test rotate_right
    ?assertEqual(6, bitwise:rotate_right(12, 1)),   % 1100 -> 0110
    ?assertEqual(3, bitwise:rotate_right(12, 2)),   % 1100 -> 0011

    % Test full rotation (32 positions should return to original)
    ?assertEqual(12, bitwise:rotate_right(12, 32)),
    ?assertEqual(12, bitwise:rotate_right(12, 0)),  % No rotation

    % Test that left and right rotations are inverses
    Original = 42,
    ?assertEqual(Original, bitwise:rotate_right(bitwise:rotate_left(Original, 5), 5)),
    ?assertEqual(Original, bitwise:rotate_left(bitwise:rotate_right(Original, 7), 7)),

    % Test error handling
    ?assertError(badarg, bitwise:rotate_left(atom, 5)),
    ?assertError(badarg, bitwise:rotate_right(5, -1)).

test_error_handling() ->
    % Test that all functions properly handle non-integer arguments
    BadArgs = [3.14, atom, "string", [], #{}, self()],

    lists:foreach(fun(BadArg) ->
        ?assertError(badarg, bitwise:bit_not(BadArg)),
        ?assertError(badarg, bitwise:bit_and(BadArg, 1)),
        ?assertError(badarg, bitwise:bit_and(1, BadArg)),
        ?assertError(badarg, bitwise:bit_or(BadArg, 1)),
        ?assertError(badarg, bitwise:bit_or(1, BadArg)),
        ?assertError(badarg, bitwise:bit_xor(BadArg, 1)),
        ?assertError(badarg, bitwise:bit_xor(1, BadArg)),
        ?assertError(badarg, bitwise:bit_shift_left(BadArg, 1)),
        ?assertError(badarg, bitwise:bit_shift_left(1, BadArg)),
        ?assertError(badarg, bitwise:bit_shift_right(BadArg, 1)),
        ?assertError(badarg, bitwise:bit_shift_right(1, BadArg)),
        ?assertError(badarg, bitwise:count_ones(BadArg)),
        ?assertError(badarg, bitwise:count_zeros(BadArg)),
        ?assertError(badarg, bitwise:count_leading_zeros(BadArg)),
        ?assertError(badarg, bitwise:count_trailing_zeros(BadArg)),
        ?assertError(badarg, bitwise:set_bit(BadArg, 0)),
        ?assertError(badarg, bitwise:clear_bit(BadArg, 0)),
        ?assertError(badarg, bitwise:toggle_bit(BadArg, 0)),
        ?assertError(badarg, bitwise:test_bit(BadArg, 0)),
        ?assertError(badarg, bitwise:rotate_left(BadArg, 1)),
        ?assertError(badarg, bitwise:rotate_right(BadArg, 1))
    end, BadArgs),

    % Test negative position arguments where not allowed
    ?assertError(badarg, bitwise:set_bit(5, -1)),
    ?assertError(badarg, bitwise:clear_bit(5, -1)),
    ?assertError(badarg, bitwise:toggle_bit(5, -1)),
    ?assertError(badarg, bitwise:test_bit(5, -1)),
    ?assertError(badarg, bitwise:rotate_left(5, -1)),
    ?assertError(badarg, bitwise:rotate_right(5, -1)).