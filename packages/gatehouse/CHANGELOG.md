# Changelog

## Unreleased

- `mix gatehouse.tier --ceiling <file>` counts the framework modules a
  product names that are neither public nor extension tier, reading each
  module's tier from the resolved dependencies that hold an `api.snapshot`,
  so a `LAGRANGE_PATH` checkout is the one read. It fails past the count the
  ceiling file holds, naming each module the files at `HEAD` did not name
  and its file, or when the file is missing; a lower count passes and prints
  the ceiling to commit. `Gatehouse.Tier.framework/1`, `references/2` and
  `verdict/3` are its parts.
- `Gatehouse.SourceRules.AshWay`, `OutsideCalls`, `StageKills`, `Telemetry`,
  `OwnerLookup` and `TestHygiene` ship the source rules a project kept its
  own copy of. Each reads `source_rules:` in `.gatehouse.exs` (`lib:`,
  `tests:`, `seams:`, and `http:`, `stages:`, `owner:`, `hygiene:` for the
  rules that name a project's modules); a rule whose key is absent checks
  nothing. `Gatehouse.SourceRules.config/0` reads the section and `seam/2`
  a rule's row of the `seams:` file.
- A keyword `gates:` names `:graph`, which runs `mix gatehouse.graph --check`
  after `compile`.
- `mix gatehouse.githooks` points `core.hooksPath` at the hooks this
  package ships: a `pre-push` that runs `mix prepush` for the trunk and
  `mix openspec.check` otherwise. A repository's own hooks path is kept.
  The hooks directory is the one the current project resolved, read at run
  time, and is written relative to the checkout's top level when it lies
  under it, so each linked worktree runs its own.
- A project whose `.gatehouse.exs` names no `tests: [lanes:]` table runs
  its one suite at its root, so the default `prepush` gate's
  `test.affected` works without a table.
- `Gatehouse.Planner.run_on/1`, `narrow/2`, `captures/2`, `existing/2` and
  `reader/0` build a planner's `plan/2`; `Gatehouse.Gates.check!/2` and
  `script!/3` are the step bodies around a check and a script.
- `graph: [root:, namespace:, contexts:, callers:, ceilings:]` measures a
  product's context graph with `Gatehouse.Graph.Tree`, and
  `Gatehouse.Graph.Surface` limits the framework modules it names to those
  a resolved dependency's `api.snapshot` lists. `Gatehouse.Graph.violations/2`
  adds the `listed export`, `ceiling` and `surface` rules;
  `mix gatehouse.graph --check` fails on all but `baseline` and `ceiling`,
  and `--write-baseline [--allow-raise]` re-measures the baseline.

## 0.1.0

- First release: gates, source rules, test selection and lanes, mutation
  runs, bookkeeping merges, doc rules, Boundary opt-out counts and
  package surface checks, extracted from the Axonn repository's `ops/` tools.
- `mix gatehouse.boundary.adopt` puts every module of a Mix project in a
  boundary.

### Breaking

- `Gatehouse.Tests.Lanes.partitioned/2` is private; a lane's cases come
  from `max_cases/1`, the table's `cases/0` shared by the lanes at once.
