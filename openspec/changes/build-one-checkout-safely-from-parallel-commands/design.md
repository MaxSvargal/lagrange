## Context

`keep_consolidated/1` (`mix.exs`) exists because compiling a path
dependency deletes the root's consolidated protocols under Mix 1.20.4
(`testing/FR-1053`). It renames `Mix.Project.consolidation_path()` to
`<path>.<os pid>`, runs `deps.loadpaths`, and renames it back when the
path is still missing. A second OS process in that window sees no
`consolidated` directory, or writes a fresh one that the first then
replaces. This is a hypothesis from the code; task 2.1 reproduces it
before that fix.

The race the gates hit is a different one (SCR-001).
`Gatehouse.Tests.Lanes.run_lanes/3` runs `compile_shared_build/1`
(`MIX_ENV=test mix compile` in the root) and then starts every lane as
its own `mix test` in its directory. `Ops.Lanes.prepare/2` seeds Hex
builds for `packages/*` only, and the `ops` directory is never compiled
before its shards start. The `affected` step splits a directory's files
by rank and by duration (`testing/FR-1243`), so one directory runs many
shards side by side: partitions of one rank, and from the next rank as
slots free up. Each shard's `mix test` compiles, Mix deletes the
consolidated protocols while it compiles a path dependency
(`testing/FR-1053`), and `Mix.Compilers.Protocol.consolidate` writes them
again, while a neighbour shard loads them or writes them too. A writer
dies with `File.Error ... consolidated/<Protocol>.beam: no such file or
directory`; a reader dies loading a protocol module (`Elixir.Enumerable`)
and its applications fail to start. `ops/mix.exs` has no
`deps.loadpaths` alias, so the lock of D1 never runs there.

## Decisions

### D1. An OS-level lock beside the build path

The lock is an exclusive `flock`-style lock on a file next to the
consolidation path, held for the rename, the `deps.loadpaths` run and the
restore. It is released by the kernel when the process dies, as the heavy
run lock is (`testing/FR-935`). A process that waits prints who holds the
lock after 5 s.

### D2. One rerun, not a loop

The `environment` signature matches a `File.Error` whose path contains
`/consolidated/`. The gate step runs once more; a second failure is red
as before, so a real fault is not hidden. It is a backstop for commands
outside the lane runner; it does not replace D3.

### D3. One compile per lane directory, then shards without compiling

Before any lane starts, `run_lanes/3` collects the distinct directories
of its `mix test` lanes (a `{:script, _}` lane is left alone) and runs
`mix compile` in each, in the test env and with the environment of the
directory's first lane, so `MIX_DEPS_PATH` and the build path are the
ones its lanes use. The table's `compiled/1` flags (`--warnings-as-errors`
in Lagrange) go to this compile, so `lib` stays as strict as before.
The directories compile one at a time: they have separate builds, but a
cold compile of several packages at once would take the memory the
lanes need. Every `mix test` lane then gets `--no-deps-check`: its
`deps.loadpaths` compiles no path dependency, and its own compile finds
the build the directory compile just wrote fresh and writes nothing, so a
lane only reads the consolidated directory.

A lane does not get `--no-compile`. Under it, Mix re-enables the
`compile` task in the lane's BEAM, so a suite's own in-process
`Mix.Task.run("compile")` (gatehouse's graph step and the checks of
`Gatehouse.StepRun` do this) compiles for real. Called from a test that
has changed its working directory with `File.cd!/2`, that compile reads
the build path relative to the fixture directory and drops every
`_build/test` path from the code path, so every module not loaded yet is
"not available" for the rest of the lane. MEASURED 2026-11-16 (dev1
prepush `59633cbc`, slice `gatehouse-r1`): 51 of 262 tests failed, 48
failure lines name a gatehouse module "not available", and the gatehouse
`ebin` was unchanged on disk since the directory compile. On the Mac seat
the same slice beside `gatehouse-r0`, with the same seed, passes 262 of
262 under `--no-deps-check`, and 4 of its files alone fail under
`--no-compile`.

The compile runs once per run, not once per rank, because the queue of
`testing/FR-1243` starts a later rank's shards while an earlier rank's
still run (`ops-r4-10of15` beside `ops-r5-1of5`).

### D4. A failed directory compile starts no lane

When any directory fails to compile, `run_lanes/3` raises before the
first lane starts, naming each failed directory with the tail of its
compiler output, as `compile_shared_build/1` does for the root. A lane
whose `lib` does not compile would fail anyway, and running the other
directories' lanes first would spend the step's time to report a
compile error late.

## Risks

- Serialising `deps.loadpaths` slows parallel commands by the length of
  one load (about 1 to 2 s on a warm build). The rehearsals of 41
  changes take seconds of waiting, not a rerun.
- D3 adds a compile per lane directory to the start of the step. On a
  warm build it is a no-op compile per directory (`testing/FR-1053`);
  each shard drops its own compile, so the step does less work overall.
- A lane tests the build of the run's start: an edit made during the
  run is not picked up. The gates run on a fixed tree, so this changes
  nothing for them.
- `--no-deps-check` on a directory that `run_lanes/3` did not compile
  would leave its path dependencies stale. D3 compiles every directory it
  starts a `mix test` lane in. The `compile: false` option keeps skipping
  only the root compile; a caller that turns the directory compile off
  gets lanes that compile themselves and their dependencies, as before.
