## Why

Two `mix` commands in one checkout at once can break each other's build.
MEASURED 2026-11-13 (orchestrator): of 41 `mix lagrange.loop rehearse`
runs started 4 at a time in one checkout, 3 crashed with `File.Error`
writing `_build/dev/lib/lagrange_workspace/consolidated/*.beam`; the same
error ended loops on 2026-11-11. MEASURED 2026-11-13 from the loop store
on the loop host: `File.Error` appears in 7 `check` events, 2 `crashed`
and 1 `stopped` event between 2026-11-10 and 2026-11-12, and every one
of them cost a rerun or a restart by hand.

There are two sites. The first is the root `mix.exs`: its
`deps.loadpaths` alias (`keep_consolidated/1`, `testing/FR-1053`)
renames the shared `consolidated` directory away for the length of the
command and renames it back afterwards, with no lock. Mix's own compile
lock does not cover the alias, so a second command that loads or writes
protocols in that window finds the directory gone or half-written.

The second, and the one the gates hit, is the lane runner (SCR-001).
`Gatehouse.Tests.Lanes.run_lanes/3` compiles only the root before the
lanes, then starts every shard of a directory as its own `mix test`
over that directory's one `_build/test`. Each shard compiles, and
compiling a path dependency deletes the consolidated protocols
(`testing/FR-1053`), so every shard consolidates them again while its
neighbours load or write the same files. MEASURED 2026-11-14 on the loop
host: shard `ops-rlast-24of68` of `land/1114N` died with `File.Error`
under `ops/_build/test/lib/lagrange_ops/consolidated/`, and the same race
failed 90 of 101 parallel rehearsals. MEASURED 2026-11-15 (orchestrator's
report, dev1 prepush `a0e60572`): shards `ops-r4-10of15` and
`ops-r5-1of5`, two ranks of the `ops` directory, failed together at
19:38 to 19:39, one with "Error loading module 'Elixir.Enumerable'" and
`Req.Finch` failing to start, the other with `File.Error` writing
`ops/_build/test/lib/lagrange_ops/consolidated/Elixir.Reactor.Argument.Build.beam`.

## What Changes

- The lane runner compiles each lane directory once, in the test env,
  before the first of its lanes starts, and every lane of that
  directory, of any partition or rank, runs without compiling its
  dependencies over a build its own compile finds fresh, so no shard
  writes a consolidated directory another shard reads, and a suite's own
  in-process compile stays a no-op. A directory that does not compile starts none of its lanes,
  and the run names it with the compiler's output (`testing/FR-1229`).
- The root alias moves and restores the consolidation directory only
  under a lock on the build path, so one command at a time does it; the
  others wait and then read a whole directory (`testing/FR-1229`).
- A gate step or loop check that fails with a `File.Error` under a
  `_build/*/consolidated` path ends `environment` and runs once more after
  the lock is free, instead of ending red or crashing the loop
  (`testing/FR-1230`). It is a backstop, not the fix: the rerun alone
  would race again.

## Non-Goals

- Running several heavy runs in one checkout faster: heavy runs still
  take turns (`testing/FR-935`).
- Fixing the Mix behaviour that `testing/FR-1053` works around.
- Other shared directories (`deps/`): `protect-the-dev-machine` owns
  those.
- A lane picking up a source edit made after its run started: lanes now
  test the build compiled at the run's start.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1229`, protocol consolidation takes turns
  per build path, with one compile per lane directory before the lanes,
  and `testing/FR-1230`, a build race is an environment end that runs
  once more.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`: `run_lanes/3`
  compiles each lane directory once (beside `compile_shared_build/1`)
  and starts its `mix test` lanes with `--no-deps-check`, graded in
  gatehouse by
  `packages/gatehouse/test/gatehouse/tests/lanes_one_compile_test.exs`.
- `mix.exs`: `keep_consolidated/1` under the lock, graded in lagrange_ops
  by `ops/test/consolidation_lock_test.exs`.
- `packages/gatehouse/lib/gatehouse/`: a build-path lock helper and the
  `environment` signature for a consolidation `File.Error`.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: one rerun of a check
  that ended with that signature.

## Target

`File.Error` under `_build/*/consolidated` in the `affected` step: 0 in
20 prepush runs on the loop host, from shards dead in 2 runs on
2026-11-14 and 2026-11-15. `File.Error` under `_build/` in the loop
store: 0 per week, from 10 in three days. 8 parallel
`mix lagrange.loop rehearse` runs in one checkout: 0 crashes in 3 tries.
