%%% @doc
%%% Test suite for the function module.
%%% @end
-module(function_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

function_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_exported/0,
      fun test_info/0,
      fun test_identity_and_constant/0,
      fun test_apply/0,
      fun test_curry/0,
      fun test_partial/0,
      fun test_compose/0,
      fun test_pipe/0,
      fun test_negate/0,
      fun test_memoize/0,
      fun test_throttle/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    % Clear process dictionary to avoid interference between tests
    erlang:erase(),
    ok.

cleanup(_) ->
    % Clean up process dictionary
    erlang:erase(),
    ok.

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_exported() ->
    % Test with exported functions
    ?assert('function':exported(erlang, '+', 2)),
    ?assert('function':exported(lists, map, 2)),
    ?assert('function':exported('function', identity, 1)),

    % Test with non-exported functions
    ?assertNot('function':exported(erlang, some_private_function, 0)),
    ?assertNot('function':exported(non_existent_module, func, 1)),

    % Test with wrong arity
    ?assertNot('function':exported(erlang, '+', 3)).

test_info() ->
    Fun = fun(X) -> X * 2 end,

    % Test basic info
    Info = 'function':info(Fun),
    ?assert(is_list(Info)),
    ?assert(length(Info) > 0),

    % Test specific info items
    Arity = 'function':info(Fun, arity),
    ?assertEqual(1, Arity),

    Type = 'function':info(Fun, type),
    ?assertEqual(local, Type),

    % Test with undefined item
    ?assertEqual(undefined, 'function':info(Fun, non_existent_item)).

test_identity_and_constant() ->
    % Test identity function
    ?assertEqual(42, 'function':identity(42)),
    ?assertEqual("hello", 'function':identity("hello")),
    ?assertEqual([1, 2, 3], 'function':identity([1, 2, 3])),

    % Test constant function
    ConstantFun = 'function':constant(42),
    ?assert(is_function(ConstantFun, 0)),
    ?assertEqual(42, ConstantFun()),
    ?assertEqual(42, ConstantFun()), % Should always return the same value

    ConstantFun2 = 'function':constant("hello"),
    ?assertEqual("hello", ConstantFun2()).

test_apply() ->
    % Test apply/2
    AddFun = fun(X, Y) -> X + Y end,
    ?assertEqual(7, 'function':apply(AddFun, [3, 4])),

    % Test apply/3
    ?assertEqual(7, 'function':apply(erlang, '+', [3, 4])),
    ?assertEqual([2, 4, 6], 'function':apply(lists, map, [fun(X) -> X * 2 end, [1, 2, 3]])),

    % Test apply/4
    ThreeArgFun = fun(A, B, C) -> A + B + C end,
    ?assertEqual(10, 'function':apply(ThreeArgFun, 2, 3, 5)).

test_curry() ->
    % Test basic currying
    AddFun = fun(X, Y) -> X + Y end,
    AddFive = 'function':curry(AddFun, [5]),
    ?assert(is_function(AddFive, 1)),
    ?assertEqual(8, AddFive(3)),
    ?assertEqual(15, AddFive(10)),

    % Test currying with multiple arguments
    ThreeArgFun = fun(A, B, C) -> A * B + C end,
    PartialFun = 'function':curry(ThreeArgFun, [2, 3]),
    ?assert(is_function(PartialFun, 1)),
    ?assertEqual(11, PartialFun(5)), % 2 * 3 + 5 = 11

    % Test currying with all arguments (should apply immediately)
    Result = 'function':curry(AddFun, [10, 20]),
    ?assertEqual(30, Result).

test_partial() ->
    % Test partial application
    ConcatFun = fun(A, B, C) -> A ++ B ++ C end,
    PartialConcat = 'function':partial(ConcatFun, ["Hello", " "]),
    ?assert(is_function(PartialConcat, 1)),
    ?assertEqual("Hello World", PartialConcat(["World"])),

    % Test with single argument partial
    AddTen = 'function':partial(fun(X, Y) -> X + Y end, [10]),
    ?assertEqual(15, AddTen([5])),

    % Test with no initial arguments
    IdentityPartial = 'function':partial(fun(X) -> X end, []),
    ?assertEqual(42, IdentityPartial([42])).

test_compose() ->
    % Test basic composition
    AddOne = fun(X) -> X + 1 end,
    MultiplyTwo = fun(X) -> X * 2 end,

    % Mathematical composition: f(g(x))
    Composed = 'function':compose([MultiplyTwo, AddOne]),
    ?assertEqual(8, Composed(3)), % (3 + 1) * 2 = 8

    % Test single function composition
    SingleComposed = 'function':compose([AddOne]),
    ?assertEqual(4, SingleComposed(3)),

    % Test empty composition (should be identity)
    EmptyComposed = 'function':compose([]),
    ?assertEqual(42, EmptyComposed(42)),

    % Test three function composition
    Square = fun(X) -> X * X end,
    ThreeComposed = 'function':compose([Square, MultiplyTwo, AddOne]),
    ?assertEqual(64, ThreeComposed(3)). % ((3 + 1) * 2)^2 = 8^2 = 64

test_pipe() ->
    % Test basic pipe
    AddOne = fun(X) -> X + 1 end,
    MultiplyTwo = fun(X) -> X * 2 end,

    % Pipeline: left-to-right application
    Result = 'function':pipe(3, [AddOne, MultiplyTwo]),
    ?assertEqual(8, Result), % (3 + 1) * 2 = 8

    % Test single function pipe
    SingleResult = 'function':pipe(5, [AddOne]),
    ?assertEqual(6, SingleResult),

    % Test empty pipe
    EmptyResult = 'function':pipe(42, []),
    ?assertEqual(42, EmptyResult),

    % Test multiple functions
    Square = fun(X) -> X * X end,
    MultiResult = 'function':pipe(2, [AddOne, MultiplyTwo, Square]),
    ?assertEqual(36, MultiResult). % ((2 + 1) * 2)^2 = 6^2 = 36

test_negate() ->
    % Test negation of boolean functions
    IsEven = fun(X) -> X rem 2 =:= 0 end,
    IsOdd = 'function':negate(IsEven),

    ?assert(IsEven(4)),
    ?assertNot(IsEven(3)),
    ?assertNot(IsOdd(4)),
    ?assert(IsOdd(3)),

    % Test complement (alias for negate)
    IsOddComplement = 'function':complement(IsEven),
    ?assertNot(IsOddComplement(4)),
    ?assert(IsOddComplement(3)),

    % Test with zero-arity function
    AlwaysTrue = fun() -> true end,
    AlwaysFalse = 'function':negate(AlwaysTrue),
    ?assertNot(AlwaysFalse()),

    % Test with two-argument function
    GreaterThan = fun(X, Y) -> X > Y end,
    LessOrEqual = 'function':negate(GreaterThan),
    ?assertNot(LessOrEqual(5, 3)),
    ?assert(LessOrEqual(3, 5)),
    ?assert(LessOrEqual(3, 3)).

test_memoize() ->
    % Create a function that we can track calls to
    process_flag(trap_exit, true),
    CounterPid = spawn_link(fun() -> counter_loop(0) end),

    ExpensiveFun = fun(X) ->
        CounterPid ! increment,
        timer:sleep(10), % Simulate expensive operation
        X * X
    end,

    MemoizedFun = 'function':memoize(ExpensiveFun),

    % First call should compute result
    ?assertEqual(25, MemoizedFun(5)),

    % Second call with same argument should return cached result
    ?assertEqual(25, MemoizedFun(5)),

    % Different argument should compute new result
    ?assertEqual(36, MemoizedFun(6)),

    % Same argument again should use cache
    ?assertEqual(25, MemoizedFun(5)),

    % Check that the expensive function was called the expected number of times
    CounterPid ! {get, self()},
    receive
        {count, Count} -> ?assertEqual(2, Count) % Only called twice
    after 100 -> ?assert(false)
    end,

    CounterPid ! stop.

test_throttle() ->
    % Test throttling functionality
    CounterPid = spawn_link(fun() -> counter_loop(0) end),

    IncrementFun = fun() ->
        CounterPid ! increment,
        ok
    end,

    % Throttle to once per 100ms
    ThrottledFun = 'function':throttle(IncrementFun, 100),

    % First call should succeed
    ?assertEqual(ok, ThrottledFun()),

    % Immediate second call should be throttled
    ?assertError(throttled, ThrottledFun()),

    % Wait for throttle interval to pass
    timer:sleep(150),

    % Should be able to call again
    ?assertEqual(ok, ThrottledFun()),

    % Check counter was incremented only twice
    CounterPid ! {get, self()},
    receive
        {count, Count} -> ?assertEqual(2, Count)
    after 100 -> ?assert(false)
    end,

    CounterPid ! stop.

%%%=============================================================================
%%% Helper functions
%%%=============================================================================

counter_loop(Count) ->
    receive
        increment ->
            counter_loop(Count + 1);
        {get, Pid} ->
            Pid ! {count, Count},
            counter_loop(Count);
        stop ->
            ok
    end.