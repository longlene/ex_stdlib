%%% @doc
%%% Example usage of the task module.
%%% This demonstrates common patterns for concurrent programming with tasks.
%%% @end
-module(task_example).

-export([parallel_map/2, fetch_data/1, compute_sum/1]).

%%% @doc
%%% Applies a function to each element of a list in parallel.
%%% Returns the results in the same order as the input list.
%%% @end
-spec parallel_map(fun((term()) -> term()), [term()]) -> [term()].
parallel_map(Fun, List) ->
    Tasks = [task:async(fun() -> Fun(Item) end) || Item <- List],
    [task:await(Task) || Task <- Tasks].

%%% @doc
%%% Simulates fetching data from multiple sources concurrently.
%%% @end
-spec fetch_data([term()]) -> [{term(), term()}].
fetch_data(Sources) ->
    Tasks = [task:async(fun() ->
        % Simulate network delay
        timer:sleep(rand:uniform(100)),
        {Source, {data, Source, rand:uniform(1000)}}
    end) || Source <- Sources],

    [task:await(Task) || Task <- Tasks].

%%% @doc
%%% Computes the sum of a large list by dividing the work among multiple tasks.
%%% @end
-spec compute_sum([number()]) -> number().
compute_sum(List) when length(List) =< 1000 ->
    % For small lists, compute directly
    lists:sum(List);
compute_sum(List) ->
    % Split the list into chunks for parallel processing
    ChunkSize = length(List) div erlang:system_info(schedulers),
    Chunks = split_list(List, ChunkSize),

    Tasks = [task:async(fun() -> lists:sum(Chunk) end) || Chunk <- Chunks],
    PartialSums = [task:await(Task) || Task <- Tasks],
    lists:sum(PartialSums).

%% Helper function to split a list into chunks
split_list(List, ChunkSize) ->
    split_list(List, ChunkSize, []).

split_list([], _ChunkSize, Acc) ->
    lists:reverse(Acc);
split_list(List, ChunkSize, Acc) ->
    {Chunk, Rest} = lists:split(min(ChunkSize, length(List)), List),
    split_list(Rest, ChunkSize, [Chunk | Acc]).