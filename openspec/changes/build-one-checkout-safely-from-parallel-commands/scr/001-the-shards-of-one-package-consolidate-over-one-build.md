# SCR-001: the parallel shards of one package lane each consolidate protocols over one shared build, which the root alias lock never covers

Status: accepted

Recommended: accept; the lane runner compiles each lane directory once before the fan-out and its shards skip compilation, so no shard writes a shared consolidated directory.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `testing/FR-1229`, `testing/FR-1229/S1`, `testing/FR-1230`
Iterations affected: 0 (found on the loop host before task 1.1 started)
Cost to date on this criterion: $0.00

## Current text

> Every command of a checkout that moves or rewrites its consolidated
> protocols SHALL do so only while it holds an exclusive lock on that build
> path, which the operating system SHALL release when the process ends.

> #### Scenario: eight commands at once {#testing/FR-1229/S1}
> - **GIVEN** a fixture project with a path dependency and consolidated protocols
> - **WHEN** eight OS processes run `mix run -e` against it at the same moment
> - **THEN** every process exits 0 and the consolidated directory holds every protocol afterwards

Proposal, Impact: "`mix.exs`: `keep_consolidated/1` under the lock". Design
D1: the lock is held "for the rename, the `deps.loadpaths` run and the
restore" of the root alias.

## Evidence

MEASURED 2026-11-14, `land/1114N` prepush on the loop host: the `affected`
step ran several `ops-rlast-NofM` shards of the `ops` lane side by side
over one `ops/_build/test`; shard `ops-rlast-24of68` died with
`File.Error could not write
.../_build/test/lib/lagrange_ops/consolidated/Elixir.DBConnection.Query.beam:
no such file or directory`, raised from
`Mix.Compilers.Protocol.consolidate` while another shard consolidated the
same directory. MEASURED 2026-11-14: the same `_build` consolidation race
failed 90 of 101 parallel rehearsals, against 3 of 41 in this change's
own measurement of 2026-11-13.

Read on `a2a819ae7`:

- `Gatehouse.Tests.Lanes.run_lanes/3` compiles only the root before the
  lanes (`compile_shared_build/1`: `MIX_ENV=test mix compile` in the
  root), then starts every lane as its own `mix test` in its directory.
- `Ops.Lanes.prepare/2` seeds hex builds only for `packages/*`
  directories; the `ops` directory, a Mix project of its own, is never
  compiled before its shards start.
- A partitioned lane split by rank (`Gatehouse.Tests.Risk.named/2`,
  `-r<rank>`) runs its shards with pooled `MIX_TEST_PARTITION` numbers
  side by side (`testing/FR-1243`), each in the same directory and build.
- `ops/mix.exs` has no `deps.loadpaths` alias, so the lock of D1 never
  runs there, while compiling a path dependency deletes the consolidated
  protocols (`testing/FR-1053`) and every shard consolidates them again.

## Why the loop cannot satisfy it

The race the gate hits is Mix's own consolidation inside each shard's
compile, not the root alias's rename. Task 1.1 reproduces S1 over a
fixture that copies the root alias, and the lock of D1 makes S1 green,
while 68 shards of one package keep rewriting one consolidated directory.
`testing/FR-1230` would then rerun a dead shard once, which hides a race
that hit 90 runs of 101 instead of removing it. The requirement's text
covers every command, but the plan's single site cannot meet it for the
lane runner.

## Fault layer

Plan

Design D1 and the proposal's Impact place the whole fix in the root
alias. The requirement needs a second site: the runner that fans out
shards of one directory.

## Proposed replacement

`testing/FR-1229`, added after the first sentence:

> The lane runner SHALL compile, in the test env, each directory its lanes
> run in once before the first lane of that directory starts, and each
> lane SHALL then run with its compilation skipped, so that no lane writes
> the consolidated protocols of a build it shares with another lane. A
> directory whose compilation fails SHALL start none of its lanes, and the
> run SHALL name the directory and the compiler's output.

New scenarios:

> #### Scenario: the shards of one directory share one compile {#testing/FR-1229/S3}
> - **GIVEN** a fixture lane table with one directory, a path dependency and a protocol, split into 8 partitions over one `_build/test`
> - **WHEN** the lane runner runs the 8 shards side by side, 20 times
> - **THEN** every shard of every run exits 0, the consolidated directory's files keep the modification time they had when the first shard started, and no output holds a `File.Error`

> #### Scenario: a directory that does not compile starts no shard {#testing/FR-1229/S4}
> - **GIVEN** the fixture of S3 with a compile error in its `lib/`
> - **WHEN** the lane runner runs it
> - **THEN** no `mix test` of that directory starts, and the run fails naming the directory and the compile error

## Target

`File.Error` under `_build/*/consolidated` in the `affected` step: 0 in 20
prepush runs on the loop host, from 1 dead shard in one run on
2026-11-14. 101 parallel rehearsals: 0 failures from the race, from 90.

## Behavior change?

**YES**

The runner gains one compile per lane directory and its lanes stop
compiling; a lane can no longer pick up a source edit made after the
run started.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (scenarios `testing/FR-1229/S3` and `S4`)
- [ ] specs/testing/spec.md (`testing/FR-1229` text and scenarios)
- [ ] tasks.md (regenerate: a task for `Gatehouse.Tests.Lanes.run_lanes/3` and `compile_shared_build/1` in `packages/gatehouse`, tests in `packages/gatehouse/test/gatehouse/tests/`)
- [ ] tests for `testing/FR-1229/S3` and `S4`

## Alternatives considered

- Hold the D1 lock inside every lane directory's `mix.exs` too:
  rejected, the shards still take turns consolidating the same files on
  every start, and each package project would carry the alias.
- Each shard skips consolidation and loads unconsolidated protocols:
  rejected as the default, the tests then run on a different protocol
  dispatch than the product; acceptable for a directory the design shows
  cannot be compiled once.
- Rely on the one rerun of `testing/FR-1230`: rejected, at 90 of 101 the
  rerun races again and the step stays red.

## Decision

By: person
Date: 2026-11-14
Rationale: accepted as recommended; each lane directory compiles and consolidates once before the fan-out, the shards run without compiling, so a shard never rewrites a shared consolidated directory; a single rerun does not stand in for the fix. Evidence: land/1114N prepush shard ops-rlast-24of68 and 90 of 101 parallel rehearsals, 2026-11-14. The orchestrator decided for the owner under standing permission 13 (full autonomy, granted in chat on 2026-11-14).
