# Examples

This directory contains example code demonstrating how to use the ex_stdlib modules.

## Agent Examples

### counter_example.erl

Demonstrates how to use the `agent` module to create a simple counter:

```erlang
% Start a counter with initial value 0
{ok, Counter} = counter_example:start_link(0).

% Get current value
0 = counter_example:value(Counter).

% Increment the counter
ok = counter_example:increment(Counter).
1 = counter_example:value(Counter).

% Add a specific amount
ok = counter_example:add(Counter, 5).
6 = counter_example:value(Counter).

% Decrement
ok = counter_example:decrement(Counter).
5 = counter_example:value(Counter).

% Stop the counter
ok = counter_example:stop(Counter).
```

## Task Examples

### task_example.erl

Demonstrates various patterns for concurrent programming with the `task` module:

#### Parallel Map

Apply a function to each element of a list concurrently:

```erlang
Results = task_example:parallel_map(fun(X) -> X * 2 end, [1, 2, 3, 4, 5]).
% Result: [2, 4, 6, 8, 10]
```

#### Concurrent Data Fetching

Simulate fetching data from multiple sources concurrently:

```erlang
Data = task_example:fetch_data([source1, source2, source3]).
% Result: [{source1, {data, source1, 724}}, ...]
```

#### Parallel Computation

Compute the sum of a large list by dividing work among multiple tasks:

```erlang
Sum = task_example:compute_sum(lists:seq(1, 100)).
% Result: 5050
```

## Registry Examples

### registry_example.erl

Demonstrates various patterns for process registration and discovery:

#### Basic Registration

```erlang
% Start a registry and register a service
registry_example:start_registry().
```

#### Pub-Sub Pattern

```erlang
% Demonstrates publish-subscribe messaging
registry_example:pubsub_example().
```

#### Service Discovery

```erlang
% Shows how to use registry for service discovery and load balancing
registry_example:service_discovery_example().
```

## Process Examples

### process_example.erl

Demonstrates process management utilities with the `process` module:

#### Basic Process Operations

```erlang
% Check if processes are alive and get process information
process_example:basic_example().
```

#### Process Monitoring

```erlang
% Monitor processes and handle DOWN messages
process_example:monitoring_example().
```

#### Timer Functions

```erlang
% Use send_after and send_interval for delayed and periodic messages
process_example:timer_example().
```

#### Process Registration

```erlang
% Register processes by name and send messages
process_example:registration_example().
```

#### Process Dictionary

```erlang
% Store and retrieve key-value pairs in process memory
process_example:dictionary_example().
```

## Keyword Examples

### keyword_example.erl

Demonstrates keyword list operations with the `keyword` module:

#### Configuration Management

```erlang
% Merge default and user configurations
keyword_example:configuration_example().
```

#### Options Parsing

```erlang
% Parse and validate command-line options
keyword_example:options_parsing_example().
```

#### Data Manipulation

```erlang
% Update, add, and remove keyword list entries
keyword_example:data_manipulation_example().
```

#### Merging and Combining

```erlang
% Combine multiple keyword lists for complex configurations
keyword_example:merge_example().
```

## Running Examples

To run the examples, first compile the project:

```bash
rebar3 compile
```

Then start an Erlang shell with the compiled modules:

```bash
erl -pa _build/default/lib/ex_stdlib/ebin -pa examples/
```

In the shell, you can run the examples:

```erlang
% Compile examples
c(counter_example).
c(task_example).
c(registry_example).
c(process_example).
c(keyword_example).

% Run agent example
{ok, Counter} = counter_example:start_link(0).
counter_example:increment(Counter).
counter_example:value(Counter).

% Run task examples
task_example:parallel_map(fun(X) -> X * X end, [1, 2, 3, 4, 5]).

% Run process examples
process_example:basic_example().
process_example:monitoring_example().

% Run keyword examples
keyword_example:configuration_example().
keyword_example:options_parsing_example().
```