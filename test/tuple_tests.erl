%%% @doc
%%% Test suite for the tuple module.
%%% @end
-module(tuple_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

tuple_test_() ->
    [
     fun test_duplicate/0,
     fun test_insert_at/0,
     fun test_delete_at/0,
     fun test_append/0,
     fun test_to_list_from_list/0,
     fun test_sum_and_product/0,
     fun test_reverse/0,
     fun test_zip_unzip/0,
     fun test_map_filter/0,
     fun test_all_any/0,
     fun test_elem_put_elem_size/0,
     fun test_error_handling/0
    ].

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_duplicate() ->
    % Test basic duplication
    ?assertEqual({hello, hello, hello}, tuple:duplicate(hello, 3)),
    ?assertEqual({42, 42}, tuple:duplicate(42, 2)),
    ?assertEqual({atom}, tuple:duplicate(atom, 1)),
    ?assertEqual({}, tuple:duplicate(anything, 0)),

    % Test with different data types
    ?assertEqual({[], [], []}, tuple:duplicate([], 3)),
    ?assertEqual({{a, b}, {a, b}}, tuple:duplicate({a, b}, 2)),

    % Test error cases
    ?assertError(badarg, tuple:duplicate(hello, -1)),
    ?assertError(badarg, tuple:duplicate(hello, 3.14)),
    ?assertError(badarg, tuple:duplicate(hello, atom)).

test_insert_at() ->
    % Test basic insertion
    ?assertEqual({foo, bar, baz}, tuple:insert_at({bar, baz}, 0, foo)),
    ?assertEqual({bar, foo, baz}, tuple:insert_at({bar, baz}, 1, foo)),
    ?assertEqual({bar, baz, foo}, tuple:insert_at({bar, baz}, 2, foo)),

    % Test insertion into empty tuple
    ?assertEqual({hello}, tuple:insert_at({}, 0, hello)),

    % Test insertion at various positions
    Tuple = {a, b, c},
    ?assertEqual({x, a, b, c}, tuple:insert_at(Tuple, 0, x)),
    ?assertEqual({a, x, b, c}, tuple:insert_at(Tuple, 1, x)),
    ?assertEqual({a, b, x, c}, tuple:insert_at(Tuple, 2, x)),
    ?assertEqual({a, b, c, x}, tuple:insert_at(Tuple, 3, x)),

    % Test error cases
    ?assertError(badarg, tuple:insert_at({a, b}, -1, x)),
    ?assertError(badarg, tuple:insert_at({a, b}, 3, x)),
    ?assertError(badarg, tuple:insert_at(not_tuple, 0, x)),
    ?assertError(badarg, tuple:insert_at({a, b}, 1.5, x)).

test_delete_at() ->
    % Test basic deletion
    ?assertEqual({bar, baz}, tuple:delete_at({foo, bar, baz}, 0)),
    ?assertEqual({foo, baz}, tuple:delete_at({foo, bar, baz}, 1)),
    ?assertEqual({foo, bar}, tuple:delete_at({foo, bar, baz}, 2)),

    % Test deletion from single element tuple
    ?assertEqual({}, tuple:delete_at({hello}, 0)),

    % Test error cases
    ?assertError(badarg, tuple:delete_at({a, b}, -1)),
    ?assertError(badarg, tuple:delete_at({a, b}, 2)),
    ?assertError(badarg, tuple:delete_at({}, 0)),
    ?assertError(badarg, tuple:delete_at(not_tuple, 0)),
    ?assertError(badarg, tuple:delete_at({a, b}, 1.5)).

test_append() ->
    % Test basic append
    ?assertEqual({foo, bar, baz}, tuple:append({foo, bar}, baz)),
    ?assertEqual({hello}, tuple:append({}, hello)),

    % Test append various data types
    ?assertEqual({1, 2, 3, [4, 5]}, tuple:append({1, 2, 3}, [4, 5])),
    ?assertEqual({a, {b, c}}, tuple:append({a}, {b, c})),

    % Test error cases
    ?assertError(badarg, tuple:append(not_tuple, value)).

test_to_list_from_list() ->
    % Test to_list
    ?assertEqual([foo, bar, baz], tuple:to_list({foo, bar, baz})),
    ?assertEqual([], tuple:to_list({})),
    ?assertEqual([1, 2, 3], tuple:to_list({1, 2, 3})),

    % Test from_list
    ?assertEqual({foo, bar, baz}, tuple:from_list([foo, bar, baz])),
    ?assertEqual({}, tuple:from_list([])),
    ?assertEqual({1, 2, 3}, tuple:from_list([1, 2, 3])),

    % Test round-trip conversion
    Original = {a, b, c, d},
    ?assertEqual(Original, tuple:from_list(tuple:to_list(Original))),

    % Test error cases
    ?assertError(badarg, tuple:to_list(not_tuple)),
    ?assertError(badarg, tuple:from_list(not_list)).

test_sum_and_product() ->
    % Test sum
    ?assertEqual(6, tuple:sum({1, 2, 3})),
    ?assertEqual(510, tuple:sum({255, 255})),
    ?assertEqual(255.0, tuple:sum({255, 0.0})),
    ?assertEqual(0, tuple:sum({})),
    ?assertEqual(0, tuple:sum({0})),

    % Test product
    ?assertEqual(6, tuple:product({1, 2, 3})),
    ?assertEqual(65025, tuple:product({255, 255})),
    ?assertEqual(255.0, tuple:product({255, 1.0})),
    ?assertEqual(1, tuple:product({})),
    ?assertEqual(5, tuple:product({5})),
    ?assertEqual(0, tuple:product({1, 0, 3})),

    % Test with negative numbers
    ?assertEqual(-1, tuple:sum({1, -2})),
    ?assertEqual(-6, tuple:product({1, -2, 3})),

    % Test error cases
    ?assertError(badarg, tuple:sum(not_tuple)),
    ?assertError(badarg, tuple:product(not_tuple)).

test_reverse() ->
    % Test basic reverse
    ?assertEqual({c, b, a}, tuple:reverse({a, b, c})),
    ?assertEqual({3, 2, 1}, tuple:reverse({1, 2, 3})),
    ?assertEqual({}, tuple:reverse({})),
    ?assertEqual({hello}, tuple:reverse({hello})),

    % Test with mixed types
    ?assertEqual({world, 42, hello}, tuple:reverse({hello, 42, world})),

    % Test error cases
    ?assertError(badarg, tuple:reverse(not_tuple)).

test_zip_unzip() ->
    % Test zip
    ?assertEqual({{a, 1}, {b, 2}, {c, 3}}, tuple:zip({a, b, c}, {1, 2, 3})),
    ?assertEqual({{a, 1}, {b, 2}}, tuple:zip({a, b}, {1, 2, 3})),
    ?assertEqual({{a, 1}}, tuple:zip({a, b, c}, {1})),
    ?assertEqual({}, tuple:zip({}, {1, 2, 3})),
    ?assertEqual({}, tuple:zip({a, b}, {})),

    % Test unzip
    ?assertEqual({{a, b, c}, {1, 2, 3}}, tuple:unzip({{a, 1}, {b, 2}, {c, 3}})),
    ?assertEqual({{}, {}}, tuple:unzip({})),
    ?assertEqual({{hello}, {world}}, tuple:unzip({{hello, world}})),

    % Test zip/unzip round-trip
    Original1 = {a, b, c},
    Original2 = {1, 2, 3},
    Zipped = tuple:zip(Original1, Original2),
    {Unzipped1, Unzipped2} = tuple:unzip(Zipped),
    ?assertEqual(Original1, Unzipped1),
    ?assertEqual(Original2, Unzipped2),

    % Test error cases
    ?assertError(badarg, tuple:zip(not_tuple, {1, 2})),
    ?assertError(badarg, tuple:zip({a, b}, not_tuple)),
    ?assertError(badarg, tuple:unzip(not_tuple)).

test_map_filter() ->
    % Test map
    ?assertEqual({2, 4, 6}, tuple:map(fun(X) -> X * 2 end, {1, 2, 3})),
    ?assertEqual({}, tuple:map(fun(X) -> X end, {})),
    ?assertEqual({a, a, a}, tuple:map(fun(_) -> a end, {1, 2, 3})),

    % Test map with different transformations
    ?assertEqual({"1", "2", "3"}, tuple:map(fun(X) -> integer_to_list(X) end, {1, 2, 3})),

    % Test filter
    ?assertEqual({2, 4}, tuple:filter(fun(X) -> X rem 2 =:= 0 end, {1, 2, 3, 4})),
    ?assertEqual({}, tuple:filter(fun(_) -> false end, {1, 2, 3})),
    ?assertEqual({1, 2, 3}, tuple:filter(fun(_) -> true end, {1, 2, 3})),
    ?assertEqual({}, tuple:filter(fun(X) -> X > 5 end, {1, 2, 3})),

    % Test error cases
    ?assertError(badarg, tuple:map(not_function, {1, 2})),
    ?assertError(badarg, tuple:map(fun(X) -> X end, not_tuple)),
    ?assertError(badarg, tuple:filter(not_function, {1, 2})),
    ?assertError(badarg, tuple:filter(fun(X) -> X end, not_tuple)).

test_all_any() ->
    % Test all
    ?assertEqual(true, tuple:all(fun(X) -> X > 0 end, {1, 2, 3})),
    ?assertEqual(false, tuple:all(fun(X) -> X > 2 end, {1, 2, 3})),
    ?assertEqual(true, tuple:all(fun(_) -> false end, {})), % vacuous truth
    ?assertEqual(true, tuple:all(fun(X) -> X =:= a end, {a, a, a})),

    % Test any
    ?assertEqual(true, tuple:any(fun(X) -> X > 2 end, {1, 2, 3})),
    ?assertEqual(false, tuple:any(fun(X) -> X > 5 end, {1, 2, 3})),
    ?assertEqual(false, tuple:any(fun(_) -> true end, {})), % empty case
    ?assertEqual(true, tuple:any(fun(X) -> X =:= b end, {a, b, c})),
    ?assertEqual(false, tuple:any(fun(X) -> X =:= d end, {a, b, c})),

    % Test error cases
    ?assertError(badarg, tuple:all(not_function, {1, 2})),
    ?assertError(badarg, tuple:all(fun(X) -> X end, not_tuple)),
    ?assertError(badarg, tuple:any(not_function, {1, 2})),
    ?assertError(badarg, tuple:any(fun(X) -> X end, not_tuple)).

test_elem_put_elem_size() ->
    Tuple = {foo, bar, baz},

    % Test elem (0-based indexing)
    ?assertEqual(foo, tuple:elem(Tuple, 0)),
    ?assertEqual(bar, tuple:elem(Tuple, 1)),
    ?assertEqual(baz, tuple:elem(Tuple, 2)),

    % Test put_elem (0-based indexing)
    ?assertEqual({hello, bar, baz}, tuple:put_elem(Tuple, 0, hello)),
    ?assertEqual({foo, world, baz}, tuple:put_elem(Tuple, 1, world)),
    ?assertEqual({foo, bar, test}, tuple:put_elem(Tuple, 2, test)),

    % Test size
    ?assertEqual(3, tuple:size(Tuple)),
    ?assertEqual(0, tuple:size({})),
    ?assertEqual(1, tuple:size({single})),

    % Test error cases for elem
    ?assertError(badarg, tuple:elem(Tuple, -1)),
    ?assertError(badarg, tuple:elem(Tuple, 3)),
    ?assertError(badarg, tuple:elem(not_tuple, 0)),
    ?assertError(badarg, tuple:elem(Tuple, 1.5)),

    % Test error cases for put_elem
    ?assertError(badarg, tuple:put_elem(Tuple, -1, value)),
    ?assertError(badarg, tuple:put_elem(Tuple, 3, value)),
    ?assertError(badarg, tuple:put_elem(not_tuple, 0, value)),
    ?assertError(badarg, tuple:put_elem(Tuple, 1.5, value)),

    % Test error cases for size
    ?assertError(badarg, tuple:size(not_tuple)).

test_error_handling() ->
    % Test that all functions properly handle non-tuple arguments
    BadArgs = [atom, "string", [], #{}, 123, 3.14, self()],

    lists:foreach(fun(BadArg) ->
        ?assertError(badarg, tuple:to_list(BadArg)),
        ?assertError(badarg, tuple:sum(BadArg)),
        ?assertError(badarg, tuple:product(BadArg)),
        ?assertError(badarg, tuple:reverse(BadArg)),
        ?assertError(badarg, tuple:append(BadArg, value)),
        ?assertError(badarg, tuple:map(fun(X) -> X end, BadArg)),
        ?assertError(badarg, tuple:filter(fun(_) -> true end, BadArg)),
        ?assertError(badarg, tuple:all(fun(_) -> true end, BadArg)),
        ?assertError(badarg, tuple:any(fun(_) -> true end, BadArg)),
        ?assertError(badarg, tuple:elem(BadArg, 0)),
        ?assertError(badarg, tuple:put_elem(BadArg, 0, value)),
        ?assertError(badarg, tuple:size(BadArg)),
        ?assertError(badarg, tuple:insert_at(BadArg, 0, value)),
        ?assertError(badarg, tuple:delete_at(BadArg, 0)),
        ?assertError(badarg, tuple:zip(BadArg, {1, 2})),
        ?assertError(badarg, tuple:zip({1, 2}, BadArg)),
        ?assertError(badarg, tuple:unzip(BadArg))
    end, BadArgs),

    % Test that from_list properly handles non-list arguments
    % Note: strings are lists in Erlang, so they're valid
    NonListArgs = [atom, #{}, 123, 3.14, self()],
    lists:foreach(fun(BadArg) ->
        ?assertError(badarg, tuple:from_list(BadArg))
    end, NonListArgs),

    % Test invalid function arguments
    ?assertError(badarg, tuple:map(not_function, {1, 2})),
    ?assertError(badarg, tuple:filter(not_function, {1, 2})),
    ?assertError(badarg, tuple:all(not_function, {1, 2})),
    ?assertError(badarg, tuple:any(not_function, {1, 2})),

    % Test invalid indices
    TestTuple = {a, b, c},
    ?assertError(badarg, tuple:elem(TestTuple, -1)),
    ?assertError(badarg, tuple:elem(TestTuple, 3)),
    ?assertError(badarg, tuple:put_elem(TestTuple, -1, value)),
    ?assertError(badarg, tuple:put_elem(TestTuple, 3, value)),
    ?assertError(badarg, tuple:insert_at(TestTuple, -1, value)),
    ?assertError(badarg, tuple:insert_at(TestTuple, 4, value)),
    ?assertError(badarg, tuple:delete_at(TestTuple, -1)),
    ?assertError(badarg, tuple:delete_at(TestTuple, 3)).