## ADDED Requirements

### Requirement: `testing/FR-1425` - the time budget step computes no selection outside a hand-back

Outside a hand-back, the `time_budget` step SHALL judge each file from the recorded durations alone, and SHALL NOT compute the test files the diff selects nor rerun any file. At a hand-back it SHALL compute the selection and rerun the selected files over budget as `testing/FR-1103` says.

#### Scenario: a precommit reads no diff {#testing/FR-1425/S1}
- **GIVEN** a checkout whose recorded durations hold one file over its budget, and a selection function that counts its calls
- **WHEN** the `time_budget` step runs without `GATEHOUSE_HANDBACK=1`
- **THEN** the selection function is called 0 times, no file is rerun, and the step warns naming the file as reported, not refused

#### Scenario: a hand-back still selects {#testing/FR-1425/S2}
- **GIVEN** the checkout of S1 whose diff selects the file
- **WHEN** the `time_budget` step runs with `GATEHOUSE_HANDBACK=1`
- **THEN** the selection function is called once and the file is rerun alone once

## MODIFIED Requirements

### Requirement: `testing/FR-1229` - the lanes of one directory share one compile

The lane runner SHALL compile, in the test env, each directory its lanes
run in once before the first lane of that directory starts, and each
lane SHALL then run without compiling its dependencies, over a build its
own compile finds fresh, so that no lane writes the consolidated
protocols of a build it shares with another lane. A compile that a
lane's suite runs in its own process SHALL then change nothing and SHALL
leave the build on the code path, whatever the test's working directory. This
SHALL hold for every lane of a directory, whether it is a partition of
one lane or a lane of another rank. A directory whose compilation fails
SHALL start none of its lanes, and the run SHALL name the directory and
the compiler's output.

#### Scenario: the shards of one directory share one compile {#testing/FR-1229/S3}
- **GIVEN** a fixture lane table with one directory, a path dependency and a protocol, whose lanes over one `_build/test` are 8 shards: partitions of one lane and lanes of two ranks
- **WHEN** the lane runner runs the 8 shards side by side, 5 times in every gate that selects the check and 20 times in `mix test.tiers`
- **THEN** every shard of every run exits 0, a module of the app that no test loaded before an in-process compile from another directory still loads after it, the consolidated directory's files keep the modification time they had when the first shard started, and no output holds a `File.Error` or a failure to load a protocol module

#### Scenario: a directory that does not compile starts no shard {#testing/FR-1229/S4}
- **GIVEN** the fixture of S3 with a compile error in its `lib/`
- **WHEN** the lane runner runs it
- **THEN** no `mix test` of that directory starts, and the run fails naming the directory and the compile error
