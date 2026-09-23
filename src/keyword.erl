%%% @doc
%%% A keyword list is a list of two-element tuples where the first element
%%% is an atom (the key) and the second element is any term (the value).
%%%
%%% Keyword lists provide a convenient way to associate keys with values
%%% and are commonly used for options and configuration parameters.
%%%
%%% This module provides functions for working with keyword lists,
%%% following the semantics of Elixir's Keyword module. Keys may appear
%%% more than once: getters return the first occurrence, while functions
%%% that set a key (put/3, replace/3, update/4...) leave a single entry
%%% for it.
%%%
%%% Where Elixir uses `nil' for a missing value, this module uses
%%% `undefined'. Elixir's raising (`!') variants are either provided under
%%% a different arity (update/3, fetch/3) or left out.
%%%
%%% Examples:
%%% ```
%%% Options = [{port, 8080}, {host, "localhost"}, {ssl, true}],
%%% 8080 = keyword:get(Options, port, 3000),
%%% [{timeout, 5000} | Options] = keyword:put(Options, timeout, 5000),
%%% {ok, [{port, 80}, {host, "a"}]} = keyword:validate([{host, "a"}], [host, {port, 80}]).
%%% '''
%%% @end
-module(keyword).

%% API
-export([get/2, get/3, get_lazy/3, get_values/2]).
-export([put/3, put_new/3, put_new_lazy/3, replace/3, replace_lazy/3]).
-export([update/3, update/4, get_and_update/3]).
-export([delete/2, delete_first/2]).
-export([has_key/2, keys/1, values/1, to_list/1]).
-export([merge/2, merge/3, intersect/2, intersect/3]).
-export([take/2, drop/2, split/2, split_with/2, filter/2, reject/2]).
-export([pop/2, pop/3, pop_lazy/3, pop_first/2, pop_first/3, pop_values/2]).
-export([equal/2, keyword/1, new/0, new/1, new/2, from_keys/2]).
-export([fetch/2, fetch/3]).
-export([validate/2]).

%% Types
-type keyword() :: [{atom(), term()}].
-type key() :: atom().
-type value() :: term().

-export_type([keyword/0, key/0, value/0]).

%%% @doc
%%% Gets the first value associated with the given key, or `undefined'.
%%% @end
-spec get(keyword(), key()) -> value() | undefined.
get(Keywords, Key) ->
    get(Keywords, Key, undefined).

%%% @doc
%%% Gets the first value associated with the given key, or `Default'.
%%% @end
-spec get(keyword(), key(), value()) -> value().
get(Keywords, Key, Default) ->
    case lists:keyfind(Key, 1, Keywords) of
        {Key, Value} -> Value;
        false -> Default
    end.

%%% @doc
%%% Gets the first value associated with the given key. If the key is
%%% missing, `Fun' is called and its result returned. Useful when the
%%% default is expensive to compute.
%%% @end
-spec get_lazy(keyword(), key(), fun(() -> value())) -> value().
get_lazy(Keywords, Key, Fun) when is_function(Fun, 0) ->
    case lists:keyfind(Key, 1, Keywords) of
        {Key, Value} -> Value;
        false -> Fun()
    end.

%%% @doc
%%% Gets all values associated with the given key, in order.
%%% @end
-spec get_values(keyword(), key()) -> [value()].
get_values(Keywords, Key) ->
    [Value || {K, Value} <- Keywords, K =:= Key].

%%% @doc
%%% Puts the given value under the given key.
%%%
%%% Any existing entries for the key are removed and the new entry is
%%% added to the front of the list.
%%% @end
-spec put(keyword(), key(), value()) -> keyword().
put(Keywords, Key, Value) when is_atom(Key) ->
    [{Key, Value} | delete(Keywords, Key)].

%%% @doc
%%% Puts the given value under the given key, unless the key already exists.
%%% @end
-spec put_new(keyword(), key(), value()) -> keyword().
put_new(Keywords, Key, Value) when is_atom(Key) ->
    case has_key(Keywords, Key) of
        true -> Keywords;
        false -> [{Key, Value} | Keywords]
    end.

%%% @doc
%%% Like put_new/3, but the value is computed by `Fun' only if the key
%%% does not exist.
%%% @end
-spec put_new_lazy(keyword(), key(), fun(() -> value())) -> keyword().
put_new_lazy(Keywords, Key, Fun) when is_atom(Key), is_function(Fun, 0) ->
    case has_key(Keywords, Key) of
        true -> Keywords;
        false -> [{Key, Fun()} | Keywords]
    end.

%%% @doc
%%% Puts a value under the given key only if the key already exists.
%%%
%%% The first entry is replaced in place and any other entries for the
%%% key are removed. If the key does not exist, the list is returned
%%% unchanged.
%%% @end
-spec replace(keyword(), key(), value()) -> keyword().
replace(Keywords, Key, Value) when is_atom(Key) ->
    replace_lazy(Keywords, Key, fun(_) -> Value end).

%%% @doc
%%% Like replace/3, but the new value is computed by applying `Fun' to
%%% the current value.
%%% @end
-spec replace_lazy(keyword(), key(), fun((value()) -> value())) -> keyword().
replace_lazy([{Key, Value} | Rest], Key, Fun) when is_function(Fun, 1) ->
    [{Key, Fun(Value)} | delete(Rest, Key)];
replace_lazy([{_, _} = Pair | Rest], Key, Fun) ->
    [Pair | replace_lazy(Rest, Key, Fun)];
replace_lazy([], _Key, _Fun) ->
    [].

%%% @doc
%%% Updates the value under the given key by applying `Fun' to it.
%%%
%%% Other entries for the key are removed. Raises `{badkey, Key}' if the
%%% key does not exist (Elixir's `update!/3').
%%% @end
-spec update(keyword(), key(), fun((value()) -> value())) -> keyword().
update(Keywords, Key, Fun) when is_atom(Key), is_function(Fun, 1) ->
    case has_key(Keywords, Key) of
        true -> replace_lazy(Keywords, Key, Fun);
        false -> error({badkey, Key})
    end.

%%% @doc
%%% Updates the value under the given key by applying `Fun' to it.
%%%
%%% Other entries for the key are removed. If the key does not exist,
%%% `{Key, Default}' is appended to the end of the list (`Fun' is not
%%% called).
%%% @end
-spec update(keyword(), key(), value(), fun((value()) -> value())) -> keyword().
update(Keywords, Key, Default, Fun) when is_atom(Key), is_function(Fun, 1) ->
    case has_key(Keywords, Key) of
        true -> replace_lazy(Keywords, Key, Fun);
        false -> Keywords ++ [{Key, Default}]
    end.

%%% @doc
%%% Gets the value under the given key and updates it, in one pass.
%%%
%%% `Fun' receives the current value (or `undefined' if the key is
%%% missing) and returns either `{Get, NewValue}' or `pop'. With
%%% `{Get, NewValue}', the result is `{Get, NewKeywords}' where the first
%%% entry is updated in place (or `{Key, NewValue}' is prepended if the key
%%% was missing) and other entries for the key are removed. With `pop', the
%%% result is `{CurrentValue, KeywordsWithoutKey}'.
%%% @end
-spec get_and_update(keyword(), key(), fun((value() | undefined) -> {term(), value()} | pop)) ->
    {term(), keyword()}.
get_and_update(Keywords, Key, Fun) when is_atom(Key), is_function(Fun, 1) ->
    get_and_update(Keywords, [], Key, Fun).

get_and_update([{Key, Current} | Rest], Acc, Key, Fun) ->
    case Fun(Current) of
        {Get, Value} -> {Get, lists:reverse(Acc, [{Key, Value} | delete(Rest, Key)])};
        pop -> {Current, lists:reverse(Acc, delete(Rest, Key))};
        Other -> error({bad_return_value, Other})
    end;
get_and_update([{_, _} = Pair | Rest], Acc, Key, Fun) ->
    get_and_update(Rest, [Pair | Acc], Key, Fun);
get_and_update([], Acc, Key, Fun) ->
    case Fun(undefined) of
        {Get, Value} -> {Get, [{Key, Value} | lists:reverse(Acc)]};
        pop -> {undefined, lists:reverse(Acc)};
        Other -> error({bad_return_value, Other})
    end.

%%% @doc
%%% Deletes all entries with the given key.
%%% @end
-spec delete(keyword(), key()) -> keyword().
delete(Keywords, Key) ->
    case lists:keymember(Key, 1, Keywords) of
        true -> [KV || {K, _V} = KV <- Keywords, K =/= Key];
        false -> Keywords
    end.

%%% @doc
%%% Deletes the first entry with the given key.
%%% @end
-spec delete_first(keyword(), key()) -> keyword().
delete_first(Keywords, Key) ->
    lists:keydelete(Key, 1, Keywords).

%%% @doc
%%% Checks if the given key exists in the keyword list.
%%% @end
-spec has_key(keyword(), key()) -> boolean().
has_key(Keywords, Key) ->
    lists:keymember(Key, 1, Keywords).

%%% @doc
%%% Returns all keys, in order, including duplicates.
%%% @end
-spec keys(keyword()) -> [key()].
keys(Keywords) ->
    [Key || {Key, _Value} <- Keywords].

%%% @doc
%%% Returns all values, in order.
%%% @end
-spec values(keyword()) -> [value()].
values(Keywords) ->
    [Value || {_Key, Value} <- Keywords].

%%% @doc
%%% Returns the keyword list itself.
%%% @end
-spec to_list(keyword()) -> keyword().
to_list(Keywords) when is_list(Keywords) ->
    Keywords.

%%% @doc
%%% Merges two keyword lists into one.
%%%
%%% Entries of the first list whose key appears in the second list are
%%% removed, then the second list is appended. Duplicate keys within the
%%% second list are kept.
%%%
%%% ```
%%% [{b, 2}, {a, 3}, {d, 4}] = keyword:merge([{a, 1}, {b, 2}], [{a, 3}, {d, 4}]).
%%% '''
%%% @end
-spec merge(keyword(), keyword()) -> keyword().
merge(Keywords1, []) ->
    Keywords1;
merge([], Keywords2) ->
    Keywords2;
merge(Keywords1, Keywords2) ->
    keyword(Keywords2) orelse error(badarg),
    [KV || {K, _} = KV <- Keywords1, not has_key(Keywords2, K)] ++ Keywords2.

%%% @doc
%%% Merges two keyword lists, resolving conflicts with `Fun'.
%%%
%%% For each key of the second list that exists in the first one,
%%% `Fun(Key, Value1, Value2)' gives the merged value.
%%% @end
-spec merge(keyword(), keyword(), fun((key(), value(), value()) -> value())) -> keyword().
merge(Keywords1, Keywords2, Fun) when is_function(Fun, 3) ->
    keyword(Keywords1) orelse error(badarg),
    keyword(Keywords2) orelse error(badarg),
    do_merge(Keywords2, [], Keywords1, Keywords1, Fun).

do_merge([{Key, Value2} | Tail], Acc, Rest, Original, Fun) ->
    case lists:keyfind(Key, 1, Original) of
        {Key, Value1} ->
            do_merge(Tail, [{Key, Fun(Key, Value1, Value2)} | Acc], delete(Rest, Key),
                     lists:keydelete(Key, 1, Original), Fun);
        false ->
            do_merge(Tail, [{Key, Value2} | Acc], Rest, Original, Fun)
    end;
do_merge([], Acc, Rest, _Original, _Fun) ->
    Rest ++ lists:reverse(Acc).

%%% @doc
%%% Intersects two keyword lists, keeping the keys of the first list that
%%% are also in the second, with the values of the second list.
%%% @end
-spec intersect(keyword(), keyword()) -> keyword().
intersect(Keywords1, Keywords2) ->
    intersect(Keywords1, Keywords2, fun(_Key, _V1, V2) -> V2 end).

%%% @doc
%%% Intersects two keyword lists, resolving values with
%%% `Fun(Key, Value1, Value2)'.
%%% @end
-spec intersect(keyword(), keyword(), fun((key(), value(), value()) -> value())) -> keyword().
intersect(Keywords1, Keywords2, Fun) when is_function(Fun, 3) ->
    [{K, Fun(K, V1, V2)} || {K, V1} <- Keywords1, {_, V2} <- [lists:keyfind(K, 1, Keywords2)]].

%%% @doc
%%% Takes all entries with the given keys, in their original order.
%%% @end
-spec take(keyword(), [key()]) -> keyword().
take(Keywords, Keys) ->
    [KV || {Key, _Value} = KV <- Keywords, lists:member(Key, Keys)].

%%% @doc
%%% Drops all entries with the given keys.
%%% @end
-spec drop(keyword(), [key()]) -> keyword().
drop(Keywords, Keys) ->
    [KV || {Key, _Value} = KV <- Keywords, not lists:member(Key, Keys)].

%%% @doc
%%% Splits the keyword list into `{Taken, Rest}', where `Taken' holds the
%%% entries with the given keys.
%%% @end
-spec split(keyword(), [key()]) -> {keyword(), keyword()}.
split(Keywords, Keys) ->
    lists:partition(fun({Key, _}) -> lists:member(Key, Keys) end, Keywords).

%%% @doc
%%% Splits the keyword list into `{True, False}' according to `Fun',
%%% which receives each `{Key, Value}' pair.
%%% @end
-spec split_with(keyword(), fun(({key(), value()}) -> boolean())) -> {keyword(), keyword()}.
split_with(Keywords, Fun) when is_function(Fun, 1) ->
    lists:partition(Fun, Keywords).

%%% @doc
%%% Keeps the entries for which `Fun({Key, Value})' returns `true'.
%%% @end
-spec filter(keyword(), fun(({key(), value()}) -> boolean())) -> keyword().
filter(Keywords, Fun) when is_function(Fun, 1) ->
    lists:filter(Fun, Keywords).

%%% @doc
%%% Removes the entries for which `Fun({Key, Value})' returns `true'.
%%% @end
-spec reject(keyword(), fun(({key(), value()}) -> boolean())) -> keyword().
reject(Keywords, Fun) when is_function(Fun, 1) ->
    [KV || KV <- Keywords, not Fun(KV)].

%%% @doc
%%% Returns the first value for the given key and removes all its
%%% entries, or `{undefined, Keywords}' if the key is missing.
%%% @end
-spec pop(keyword(), key()) -> {value() | undefined, keyword()}.
pop(Keywords, Key) ->
    pop(Keywords, Key, undefined).

%%% @doc
%%% Returns the first value for the given key and removes all its
%%% entries, or `{Default, Keywords}' if the key is missing.
%%% @end
-spec pop(keyword(), key(), value()) -> {value(), keyword()}.
pop(Keywords, Key, Default) ->
    case lists:keyfind(Key, 1, Keywords) of
        {Key, Value} -> {Value, delete(Keywords, Key)};
        false -> {Default, Keywords}
    end.

%%% @doc
%%% Like pop/3, but the default is computed by `Fun' only when the key
%%% is missing.
%%% @end
-spec pop_lazy(keyword(), key(), fun(() -> value())) -> {value(), keyword()}.
pop_lazy(Keywords, Key, Fun) when is_function(Fun, 0) ->
    case lists:keyfind(Key, 1, Keywords) of
        {Key, Value} -> {Value, delete(Keywords, Key)};
        false -> {Fun(), Keywords}
    end.

%%% @doc
%%% Returns the first value for the given key and removes only that
%%% entry, or `error' if the key is missing.
%%% @end
-spec pop_first(keyword(), key()) -> {value(), keyword()} | error.
pop_first(Keywords, Key) ->
    case lists:keytake(Key, 1, Keywords) of
        {value, {Key, Value}, Rest} -> {Value, Rest};
        false -> error
    end.

%%% @doc
%%% Returns the first value for the given key and removes only that
%%% entry, or `{Default, Keywords}' if the key is missing.
%%% @end
-spec pop_first(keyword(), key(), value()) -> {value(), keyword()}.
pop_first(Keywords, Key, Default) ->
    case pop_first(Keywords, Key) of
        {Value, Rest} -> {Value, Rest};
        error -> {Default, Keywords}
    end.

%%% @doc
%%% Returns all values for the given key and removes all its entries.
%%% @end
-spec pop_values(keyword(), key()) -> {[value()], keyword()}.
pop_values(Keywords, Key) ->
    {Values, Rest} = lists:partition(fun({K, _}) -> K =:= Key end, Keywords),
    {[V || {_, V} <- Values], Rest}.

%%% @doc
%%% Checks if two keyword lists contain the same keys with the same
%%% values, regardless of order.
%%% @end
-spec equal(keyword(), keyword()) -> boolean().
equal(Keywords1, Keywords2) ->
    lists:sort(Keywords1) =:= lists:sort(Keywords2).

%%% @doc
%%% Checks if the given term is a keyword list.
%%% @end
-spec keyword(term()) -> boolean().
keyword(Term) when is_list(Term) ->
    lists:all(fun
        ({Key, _Value}) when is_atom(Key) -> true;
        (_) -> false
    end, Term);
keyword(_) ->
    false.

%%% @doc
%%% Creates a new empty keyword list.
%%% @end
-spec new() -> keyword().
new() ->
    [].

%%% @doc
%%% Creates a keyword list from a list of pairs, removing duplicated keys
%%% (the last one prevails). For compatibility, bare atoms are accepted
%%% and get the value `nil' (see from_keys/2).
%%% @end
-spec new([{key(), value()} | key()]) -> keyword().
new(List) when is_list(List) ->
    new(List, fun({K, V}) -> {K, V};
                 (K) when is_atom(K) -> {K, nil};
                 (_) -> error(badarg)
              end).

%%% @doc
%%% Creates a keyword list from a list, applying `Fun' to each element to
%%% get a `{Key, Value}' pair. Duplicated keys are removed (the last one
%%% prevails).
%%% @end
-spec new(list(), fun((term()) -> {key(), value()})) -> keyword().
new(List, Fun) when is_list(List), is_function(Fun, 1) ->
    lists:foldl(fun(Elem, Acc) ->
                    {K, V} = Fun(Elem),
                    is_atom(K) orelse error(badarg),
                    put_new(Acc, K, V)
                end, [], lists:reverse(List)).

%%% @doc
%%% Builds a keyword list from the given keys, all with the same value.
%%% @end
-spec from_keys([key()], value()) -> keyword().
from_keys(Keys, Value) when is_list(Keys) ->
    [case is_atom(K) of
         true -> {K, Value};
         false -> error({badarg, K})
     end || K <- Keys].

%%% @doc
%%% Fetches the first value for the given key, as `{ok, Value}' or `error'.
%%% @end
-spec fetch(keyword(), key()) -> {ok, value()} | error.
fetch(Keywords, Key) ->
    case lists:keyfind(Key, 1, Keywords) of
        {Key, Value} -> {ok, Value};
        false -> error
    end.

%%% @doc
%%% Fetches the first value for the given key, calling `error(ErrorReason)'
%%% if it is missing.
%%% @end
-spec fetch(keyword(), key(), term()) -> value().
fetch(Keywords, Key, ErrorReason) ->
    case fetch(Keywords, Key) of
        {ok, Value} -> Value;
        error -> error(ErrorReason)
    end.

%%% @doc
%%% Ensures the keyword list only has the keys given in `Values'.
%%%
%%% `Values' is a list of allowed keys, either bare atoms or
%%% `{Key, Default}' tuples. Returns `{ok, Keywords}' with the defaults
%%% of missing keys added, or `{error, BadKeys}' listing the keys that are
%%% not allowed, or that are given more than once while declared at most
%%% once in `Values'.
%%%
%%% ```
%%% {ok, [{two, 2}, {one, 1}]} = keyword:validate([{one, 1}], [one, {two, 2}]),
%%% {error, [three]} = keyword:validate([{three, 3}], [one, two]).
%%% '''
%%% @end
-spec validate(keyword(), [key() | {key(), value()}]) -> {ok, keyword()} | {error, [key()]}.
validate([], Values) when is_list(Values) ->
    {ok, move_pairs(Values, [])};
validate(Keywords, Values) when is_list(Keywords), is_list(Values) ->
    validate_merge(Keywords, Values, [], Keywords).

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

%% Port of Elixir's Keyword.validate/2 fast path.
validate_merge([], Values, ValuesPre, Original) ->
    {ok, move_pairs(Values, move_pairs(ValuesPre, Original))};
validate_merge([{Key, _} = Pair | Keywords], [Head | Tail], ValuesPre, Original)
  when is_atom(Key) ->
    case Head of
        Key -> validate_merge(Keywords, Tail, ValuesPre, Original);
        {Key, _} -> validate_merge(Keywords, Tail, ValuesPre, Original);
        _ -> validate_merge([Pair | Keywords], Tail, [Head | ValuesPre], Original)
    end;
validate_merge([{Key, _} | Keywords], [], ValuesPre, Original) when is_atom(Key) ->
    case find_key(Key, ValuesPre, []) of
        {NewValues, NewValuesPre} -> validate_merge(Keywords, NewValues, NewValuesPre, Original);
        error -> validate_fallback(Keywords, ValuesPre, [Key])
    end;
validate_merge([_ | _], _, _, _) ->
    error(badarg).

validate_fallback([{Key, _} | Keywords], Values, BadKeys) when is_atom(Key) ->
    case find_key(Key, Values, []) of
        {Rest, Acc} -> validate_fallback(Keywords, Rest ++ Acc, BadKeys);
        error -> validate_fallback(Keywords, Values, [Key | BadKeys])
    end;
validate_fallback([], _, BadKeys) ->
    {error, BadKeys};
validate_fallback([_ | _], _, _) ->
    error(badarg).

find_key(Key, [Key | Rest], Acc) -> {Rest, Acc};
find_key(Key, [{Key, _} | Rest], Acc) -> {Rest, Acc};
find_key(Key, [Head | Tail], Acc) -> find_key(Key, Tail, [Head | Acc]);
find_key(_Key, [], _Acc) -> error.

move_pairs([Key | Rest], Acc) when is_atom(Key) -> move_pairs(Rest, Acc);
move_pairs([{Key, _} = Pair | Rest], Acc) when is_atom(Key) -> move_pairs(Rest, [Pair | Acc]);
move_pairs([], Acc) -> Acc;
move_pairs([_ | _], _) -> error(badarg).
