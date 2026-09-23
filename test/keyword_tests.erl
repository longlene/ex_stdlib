%%% @doc
%%% Test suite for the keyword module.
%%% @end
-module(keyword_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

keyword_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_get/0,
      fun test_get_with_default/0,
      fun test_get_values/0,
      fun test_put/0,
      fun test_put_new/0,
      fun test_replace/0,
      fun test_delete/0,
      fun test_delete_first/0,
      fun test_has_key/0,
      fun test_keys/0,
      fun test_values/0,
      fun test_merge/0,
      fun test_take/0,
      fun test_drop/0,
      fun test_split/0,
      fun test_pop/0,
      fun test_pop_with_default/0,
      fun test_pop_first/0,
      fun test_equal/0,
      fun test_keyword/0,
      fun test_new/0,
      fun test_fetch/0,
      fun test_complex_scenarios/0,
      fun test_lazy/0,
      fun test_update/0,
      fun test_get_and_update/0,
      fun test_merge3_intersect/0,
      fun test_filter_reject_split_with/0,
      fun test_pop_values/0,
      fun test_from_keys/0,
      fun test_validate/0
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

test_get() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {ssl, true}],

    ?assertEqual(8080, keyword:get(Keywords, port)),
    ?assertEqual("localhost", keyword:get(Keywords, host)),
    ?assertEqual(true, keyword:get(Keywords, ssl)),
    ?assertEqual(undefined, keyword:get(Keywords, timeout)),

    % Test with duplicate keys
    DuplicateKeys = [{port, 8080}, {port, 3000}, {host, "localhost"}],
    ?assertEqual(8080, keyword:get(DuplicateKeys, port)). % Should get first occurrence

test_get_with_default() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    ?assertEqual(8080, keyword:get(Keywords, port, 3000)),
    ?assertEqual(5000, keyword:get(Keywords, timeout, 5000)),
    ?assertEqual(nil, keyword:get(Keywords, missing, nil)).

test_get_values() ->
    Keywords = [{port, 8080}, {port, 3000}, {host, "localhost"}, {port, 9000}],

    ?assertEqual([8080, 3000, 9000], keyword:get_values(Keywords, port)),
    ?assertEqual(["localhost"], keyword:get_values(Keywords, host)),
    ?assertEqual([], keyword:get_values(Keywords, missing)).

test_put() ->
    Keywords = [{port, 8080}],

    NewKeywords = keyword:put(Keywords, host, "localhost"),
    ?assertEqual([{host, "localhost"}, {port, 8080}], NewKeywords),

    % Putting an existing key removes all its previous entries
    ?assertEqual([{port, 3000}, {host, "localhost"}], keyword:put(NewKeywords, port, 3000)),
    ?assertEqual([{a, 3}], keyword:put([{a, 1}, {a, 2}], a, 3)).

test_put_new() ->
    Keywords = [{port, 8080}],

    % Add new key
    NewKeywords = keyword:put_new(Keywords, host, "localhost"),
    ?assertEqual([{host, "localhost"}, {port, 8080}], NewKeywords),

    % Try to add existing key (should not change)
    SameKeywords = keyword:put_new(NewKeywords, port, 3000),
    ?assertEqual(NewKeywords, SameKeywords).

test_replace() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    % Replace existing key
    NewKeywords = keyword:replace(Keywords, port, 3000),
    ?assertEqual([{port, 3000}, {host, "localhost"}], NewKeywords),

    % Replace in place
    ?assertEqual([{host, "localhost"}, {port, 3000}],
                 keyword:replace([{host, "localhost"}, {port, 8080}], port, 3000)),

    % Replace non-existing key (unchanged)
    ?assertEqual(Keywords, keyword:replace(Keywords, ssl, true)),

    % Other entries of the key are removed
    DuplicateKeys = [{port, 8080}, {port, 9000}, {host, "localhost"}],
    ReplacedDuplicate = keyword:replace(DuplicateKeys, port, 3000),
    ?assertEqual([{port, 3000}, {host, "localhost"}], ReplacedDuplicate).

test_delete() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {port, 3000}],

    % Delete all occurrences
    NewKeywords = keyword:delete(Keywords, port),
    ?assertEqual([{host, "localhost"}], NewKeywords),

    % Delete non-existing key
    SameKeywords = keyword:delete(NewKeywords, ssl),
    ?assertEqual(NewKeywords, SameKeywords).

test_delete_first() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {port, 3000}],

    % Delete first occurrence
    NewKeywords = keyword:delete_first(Keywords, port),
    ?assertEqual([{host, "localhost"}, {port, 3000}], NewKeywords),

    % Delete non-existing key
    SameKeywords = keyword:delete_first(NewKeywords, ssl),
    ?assertEqual(NewKeywords, SameKeywords).

test_has_key() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    ?assert(keyword:has_key(Keywords, port)),
    ?assert(keyword:has_key(Keywords, host)),
    ?assertNot(keyword:has_key(Keywords, ssl)),
    ?assertNot(keyword:has_key([], port)).

test_keys() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {port, 3000}],

    ?assertEqual([port, host, port], keyword:keys(Keywords)),
    ?assertEqual([], keyword:keys([])).

test_values() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {ssl, true}],

    ?assertEqual([8080, "localhost", true], keyword:values(Keywords)),
    ?assertEqual([], keyword:values([])).

test_merge() ->
    Keywords1 = [{port, 8080}, {host, "localhost"}],
    Keywords2 = [{ssl, true}, {port, 3000}],

    Merged = keyword:merge(Keywords1, Keywords2),
    ?assertEqual([{host, "localhost"}, {ssl, true}, {port, 3000}], Merged),
    ?assertEqual([{b, 2}, {a, 3}, {d, 4}], keyword:merge([{a, 1}, {b, 2}], [{a, 3}, {d, 4}])),
    ?assertEqual([{a, 3}, {a, 4}], keyword:merge([{a, 1}], [{a, 3}, {a, 4}])),
    ?assertError(badarg, keyword:merge([{a, 1}], [not_a_pair])),

    % Test merging empty lists
    ?assertEqual(Keywords1, keyword:merge([], Keywords1)),
    ?assertEqual(Keywords2, keyword:merge(Keywords2, [])).

test_take() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {ssl, true}, {timeout, 5000}],

    Taken = keyword:take(Keywords, [port, ssl]),
    ?assertEqual([{port, 8080}, {ssl, true}], Taken),

    % Test with non-existing keys
    TakenMissing = keyword:take(Keywords, [port, missing]),
    ?assertEqual([{port, 8080}], TakenMissing),

    % Test with empty key list
    ?assertEqual([], keyword:take(Keywords, [])).

test_drop() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {ssl, true}, {timeout, 5000}],

    Dropped = keyword:drop(Keywords, [port, ssl]),
    ?assertEqual([{host, "localhost"}, {timeout, 5000}], Dropped),

    % Test with non-existing keys
    DroppedMissing = keyword:drop(Keywords, [missing]),
    ?assertEqual(Keywords, DroppedMissing),

    % Test with empty key list
    ?assertEqual(Keywords, keyword:drop(Keywords, [])).

test_split() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {ssl, true}, {timeout, 5000}],

    {Taken, Dropped} = keyword:split(Keywords, [port, ssl]),
    ?assertEqual([{port, 8080}, {ssl, true}], Taken),
    ?assertEqual([{host, "localhost"}, {timeout, 5000}], Dropped),

    % Test with empty key list
    {EmptyTaken, AllDropped} = keyword:split(Keywords, []),
    ?assertEqual([], EmptyTaken),
    ?assertEqual(Keywords, AllDropped).

test_pop() ->
    Keywords = [{port, 8080}, {host, "localhost"}, {port, 3000}],

    % Pop existing key
    {Value, Rest} = keyword:pop(Keywords, port),
    ?assertEqual(8080, Value),
    ?assertEqual([{host, "localhost"}], Rest),

    % Pop non-existing key
    {DefaultValue, SameKeywords} = keyword:pop(Keywords, ssl),
    ?assertEqual(undefined, DefaultValue),
    ?assertEqual(Keywords, SameKeywords).

test_pop_with_default() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    % Pop existing key
    {Value, Rest} = keyword:pop(Keywords, port, 3000),
    ?assertEqual(8080, Value),
    ?assertEqual([{host, "localhost"}], Rest),

    % Pop non-existing key with default
    {DefaultValue, SameKeywords} = keyword:pop(Keywords, ssl, true),
    ?assertEqual(true, DefaultValue),
    ?assertEqual(Keywords, SameKeywords).

test_pop_first() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    % Pop existing key
    {Value, Rest} = keyword:pop_first(Keywords, port),
    ?assertEqual(8080, Value),
    ?assertEqual([{host, "localhost"}], Rest),

    % Pop non-existing key
    ?assertEqual(error, keyword:pop_first(Keywords, ssl)),

    % Pop first with default
    {DefaultValue, SameKeywords} = keyword:pop_first(Keywords, ssl, true),
    ?assertEqual(true, DefaultValue),
    ?assertEqual(Keywords, SameKeywords).

test_equal() ->
    Keywords1 = [{port, 8080}, {host, "localhost"}],
    Keywords2 = [{port, 8080}, {host, "localhost"}],
    Keywords3 = [{host, "localhost"}, {port, 8080}],

    ?assert(keyword:equal(Keywords1, Keywords2)),
    ?assert(keyword:equal(Keywords1, Keywords3)), % Order does not matter
    ?assertNot(keyword:equal([{a, 1}], [{a, 2}])),
    ?assertNot(keyword:equal([{a, 1}], [{a, 1}, {a, 1}])),
    ?assert(keyword:equal([], [])).

test_keyword() ->
    % Valid keyword lists
    ?assert(keyword:keyword([])),
    ?assert(keyword:keyword([{port, 8080}])),
    ?assert(keyword:keyword([{port, 8080}, {host, "localhost"}])),

    % Invalid keyword lists
    ?assertNot(keyword:keyword(not_a_list)),
    ?assertNot(keyword:keyword([{123, value}])), % Non-atom key
    ?assertNot(keyword:keyword([{port, 8080}, invalid_tuple])),
    ?assertNot(keyword:keyword([{port}])). % Single element tuple

test_new() ->
    ?assertEqual([], keyword:new()),

    % From valid keyword list
    Keywords = [{port, 8080}, {host, "localhost"}],
    ?assertEqual(Keywords, keyword:new(Keywords)),

    % From list of atoms
    AtomList = [port, host, ssl],
    Expected = [{port, nil}, {host, nil}, {ssl, nil}],
    ?assertEqual(Expected, keyword:new(AtomList)),

    % From mixed list
    MixedList = [{port, 8080}, {host, "localhost"}],
    ?assertEqual(MixedList, keyword:new(MixedList)),

    % Duplicated keys are removed, the last one prevails
    ?assertEqual([{b, 1}, {a, 3}], keyword:new([{b, 1}, {a, 2}, {a, 3}])),
    ?assertEqual([{a, "a"}, {b, "b"}], keyword:new([a, b], fun(K) -> {K, atom_to_list(K)} end)).

test_fetch() ->
    Keywords = [{port, 8080}, {host, "localhost"}],

    % Fetch existing key
    ?assertEqual({ok, 8080}, keyword:fetch(Keywords, port)),
    ?assertEqual({ok, "localhost"}, keyword:fetch(Keywords, host)),

    % Fetch non-existing key
    ?assertEqual(error, keyword:fetch(Keywords, ssl)),

    % Fetch with error reason
    ?assertEqual(8080, keyword:fetch(Keywords, port, {key_not_found, port})),
    ?assertError({key_not_found, ssl}, keyword:fetch(Keywords, ssl, {key_not_found, ssl})).

test_complex_scenarios() ->
    % Test complex workflow
    Keywords = keyword:new(),

    % Add some configuration
    Config1 = keyword:put(Keywords, port, 8080),
    Config2 = keyword:put(Config1, host, "localhost"),
    Config3 = keyword:put(Config2, ssl, false),

    % Update configuration
    Config4 = keyword:replace(Config3, ssl, true),
    Config5 = keyword:put_new(Config4, timeout, 5000),

    % Merge with additional options
    ExtraOptions = [{pool_size, 10}, {max_connections, 100}],
    FinalConfig = keyword:merge(Config5, ExtraOptions),

    % Verify final configuration
    ?assertEqual(10, keyword:get(FinalConfig, pool_size)),
    ?assertEqual(100, keyword:get(FinalConfig, max_connections)),
    ?assertEqual(8080, keyword:get(FinalConfig, port)),
    ?assertEqual(true, keyword:get(FinalConfig, ssl)),
    ?assertEqual(5000, keyword:get(FinalConfig, timeout)),

    % Split into network and performance options
    {NetworkOpts, PerfOpts} = keyword:split(FinalConfig, [host, port, ssl]),
    ?assertEqual(3, length(NetworkOpts)),
    ?assertEqual(3, length(PerfOpts)),

    % Test that all expected keys are present
    ?assert(keyword:has_key(NetworkOpts, host)),
    ?assert(keyword:has_key(NetworkOpts, port)),
    ?assert(keyword:has_key(NetworkOpts, ssl)),
    ?assert(keyword:has_key(PerfOpts, timeout)),
    ?assert(keyword:has_key(PerfOpts, pool_size)),
    ?assert(keyword:has_key(PerfOpts, max_connections)).

test_lazy() ->
    KW = [{a, 1}],
    Boom = fun() -> error(called) end,
    ?assertEqual(1, keyword:get_lazy(KW, a, Boom)),
    ?assertEqual(13, keyword:get_lazy(KW, b, fun() -> 13 end)),
    ?assertEqual(KW, keyword:put_new_lazy(KW, a, Boom)),
    ?assertEqual([{b, 3}, {a, 1}], keyword:put_new_lazy(KW, b, fun() -> 3 end)),
    ?assertEqual([{a, 2}], keyword:replace_lazy([{a, 1}, {a, 5}], a, fun(V) -> V * 2 end)),
    ?assertEqual(KW, keyword:replace_lazy(KW, b, Boom)),
    ?assertEqual({1, []}, keyword:pop_lazy([{a, 1}, {a, 2}], a, Boom)),
    ?assertEqual({3, KW}, keyword:pop_lazy(KW, b, fun() -> 3 end)).

test_update() ->
    ?assertEqual([{a, 2}], keyword:update([{a, 1}], a, fun(V) -> V * 2 end)),
    ?assertEqual([{b, 0}, {a, 2}], keyword:update([{b, 0}, {a, 1}, {a, 5}], a, fun(V) -> V * 2 end)),
    ?assertError({badkey, b}, keyword:update([{a, 1}], b, fun(V) -> V end)),
    ?assertEqual([{a, 2}], keyword:update([{a, 1}], a, 13, fun(V) -> V * 2 end)),
    ?assertEqual([{a, 1}, {b, 11}], keyword:update([{a, 1}], b, 11, fun(V) -> V * 2 end)).

test_get_and_update() ->
    ?assertEqual({1, [{a, 2}, {b, 3}]},
                 keyword:get_and_update([{a, 1}, {b, 3}, {a, 5}], a, fun(V) -> {V, V + 1} end)),
    ?assertEqual({undefined, [{c, new}, {a, 1}]},
                 keyword:get_and_update([{a, 1}], c, fun(V) -> {V, new} end)),
    %% pop removes all entries of the key (Elixir #15604)
    ?assertEqual({1, [{b, 2}]}, keyword:get_and_update([{a, 1}, {b, 2}, {a, 3}], a, fun(_) -> pop end)),
    ?assertEqual({undefined, [{a, 1}]}, keyword:get_and_update([{a, 1}], b, fun(_) -> pop end)),
    ?assertError({bad_return_value, oops}, keyword:get_and_update([{a, 1}], a, fun(_) -> oops end)).

test_merge3_intersect() ->
    Fun = fun(_K, V1, V2) -> V1 + V2 end,
    ?assertEqual([{b, 2}, {a, 4}, {d, 4}], keyword:merge([{a, 1}, {b, 2}], [{a, 3}, {d, 4}], Fun)),
    ?assertEqual([{a, 3}], keyword:intersect([{a, 1}, {b, 2}], [{a, 3}, {d, 4}])),
    ?assertEqual([{a, 4}], keyword:intersect([{a, 1}, {b, 2}], [{a, 3}, {d, 4}], Fun)).

test_filter_reject_split_with() ->
    KW = [{a, 1}, {b, 2}, {c, 3}],
    Odd = fun({_, V}) -> V rem 2 =:= 1 end,
    ?assertEqual([{a, 1}, {c, 3}], keyword:filter(KW, Odd)),
    ?assertEqual([{b, 2}], keyword:reject(KW, Odd)),
    ?assertEqual({[{a, 1}, {c, 3}], [{b, 2}]}, keyword:split_with(KW, Odd)),
    ?assertEqual(KW, keyword:to_list(KW)).

test_pop_values() ->
    ?assertEqual({[1, 3], [{b, 2}]}, keyword:pop_values([{a, 1}, {b, 2}, {a, 3}], a)),
    ?assertEqual({[], [{b, 2}]}, keyword:pop_values([{b, 2}], a)).

test_from_keys() ->
    ?assertEqual([{a, 0}, {b, 0}], keyword:from_keys([a, b], 0)),
    ?assertError({badarg, "a"}, keyword:from_keys(["a"], 0)).

test_validate() ->
    ?assertEqual({ok, [{one, 1}]}, keyword:validate([{one, 1}], [one, two])),
    ?assertEqual({ok, [{two, 2}, {one, 1}]}, keyword:validate([{one, 1}], [one, {two, 2}])),
    ?assertEqual({ok, [{two, 2}, {one, 1}]}, keyword:validate([], [{one, 1}, {two, 2}])),
    ?assertEqual({ok, [{two, 3}]}, keyword:validate([{two, 3}], [{two, 2}])),
    ?assertEqual({ok, [{two, 3}, {one, 1}]}, keyword:validate([{two, 3}, {one, 1}], [one, two])),
    ?assertEqual({error, [three]}, keyword:validate([{three, 3}], [one, two])),
    %% a key given twice but declared once
    ?assertEqual({error, [one]}, keyword:validate([{one, 1}, {one, 2}], [one])),
    ?assertError(badarg, keyword:validate([not_a_pair], [one])),
    ?assertError(badarg, keyword:validate([{one, 1}], [one, "two"])).
