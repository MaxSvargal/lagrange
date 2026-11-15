## ADDED Requirements

### Requirement: `testing/FR-1229` - protocol consolidation takes turns per build path

Every command of a checkout that moves or rewrites its consolidated
protocols SHALL do so only while it holds an exclusive lock on that build
path, which the operating system SHALL release when the process ends.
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
A command that waits for the lock SHALL print the holder's process id
when it has waited 5 seconds.

#### Scenario: eight commands at once {#testing/FR-1229/S1}
- **GIVEN** a fixture project with a path dependency and consolidated protocols
- **WHEN** eight OS processes run `mix run -e` against it at the same moment
- **THEN** every process exits 0 and the consolidated directory holds every protocol afterwards

#### Scenario: a holder that dies {#testing/FR-1229/S2}
- **GIVEN** a process killed while it holds the lock
- **WHEN** another command starts
- **THEN** it takes the lock without waiting for a timeout

#### Scenario: the shards of one directory share one compile {#testing/FR-1229/S3}
- **GIVEN** a fixture lane table with one directory, a path dependency and a protocol, whose lanes over one `_build/test` are 8 shards: partitions of one lane and lanes of two ranks
- **WHEN** the lane runner runs the 8 shards side by side, 20 times
- **THEN** every shard of every run exits 0, a module of the app that no test loaded before an in-process compile from another directory still loads after it, the consolidated directory's files keep the modification time they had when the first shard started, and no output holds a `File.Error` or a failure to load a protocol module

#### Scenario: a directory that does not compile starts no shard {#testing/FR-1229/S4}
- **GIVEN** the fixture of S3 with a compile error in its `lib/`
- **WHEN** the lane runner runs it
- **THEN** no `mix test` of that directory starts, and the run fails naming the directory and the compile error

### Requirement: `testing/FR-1230` - a build race is an environment end that runs once more

A gate step or loop check that fails with a file error on a path under a
build's consolidated protocols SHALL end `environment`, naming the path,
and SHALL run once more after the lock of `testing/FR-1229` is free.
A second failure SHALL be reported as the step's failure.

#### Scenario: a race then a pass {#testing/FR-1230/S1}
- **GIVEN** a step whose first run fails with a file error under `_build/dev/lib/app/consolidated/` and whose second run passes
- **WHEN** the gate runs it
- **THEN** the step passes and the run records one `environment` end naming the path

#### Scenario: a fault that stays {#testing/FR-1230/S2}
- **GIVEN** a step that fails with that error twice
- **WHEN** the gate runs it
- **THEN** the step fails with the second run's output
