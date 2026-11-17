## Why

`mix openspec.check` runs on every push (gatehouse's `pre-push` hook) and
in every `mix prepush`, and an agent runs it before each hand-back that
edits `openspec/`. MEASURED 2026-11-17 on `main` at load 32 to 44 on the
14-CPU development machine: 228 s of wall clock. The step `spec refs` took
78 s, `ash sync` 8.6 s, `scenario links` 8.3 s and `openspec.status.check`
6.1 s. The steps add up to about 160 s, so about 70 s goes to boot,
compile and the run's own bookkeeping outside the steps.

A profile of `Gatehouse.OpenSpec.SpecRefs` on the same tree: the refs of
the living specs 0.1 s, the refs of the changes 2.8 s,
`ScenarioLinks.definitions/3` 4.2 s, building the resolver 3.7 s, the
1,713 plain refs 0.25 s and the 34 glob refs 140 s. Each glob ref calls
`Path.wildcard/1` on the disk
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_refs.ex:188`),
which walks `_build`, `deps`, `tmp` and nested worktrees, although
`verification/FR-073` asks only whether the glob matches a tracked file
and the check has already read `git ls-files`. `findings/3` also resolves
each baseline row twice (line 55 and line 60). The definitions the
resolver needs are read again by `scenario links` and `DependencyMet` in
the same run.

MEASURED 2026-11-17 in a fresh lane worktree of the same `main`, which
holds no nested worktrees, at load 54 to 72: 110.6 s of wall clock, the
steps about 97 s of it. There `spec refs` took 4.9 s, `ash sync` 31.3 s,
`scenario links` 11.3 s, `openspec.status.check` 4.5 s, `archive
binaries` 4.4 s and `evidence` 4.0 s, and 15 more steps took 1 to 3 s
each. The 32 steps run one after another, though most only read the tree,
and each check loads the OpenSpec tree again.

## What Changes

- **A time budget per step and per run** (`gates/FR-027`). A
  `Gatehouse.Step` may carry `budget_s`, and a gate run a total. A step
  over its budget prints a warning naming the step, its time and its
  budget, and keeps its status; a run over its total says so in its
  summary.
- **`mix openspec.check` within 30 s** (`gates/FR-028`). Each step gets a
  5 s budget and the run 30 s. The steps that only read the tree run side
  by side, and the inputs several checks read, the loaded OpenSpec tree,
  the tracked file list and the source definitions, are computed once per
  run. The time outside the
  steps is profiled and its dominant part removed.
- **Glob refs resolve in memory** (`gates/FR-029`). `spec refs` matches a
  glob against the tracked paths it already holds, reads no directory to
  do so, and resolves each distinct ref once.

## Non-Goals

- Changing what any check finds, except that a glob ref matching only an
  untracked file now names nothing, as `verification/FR-073` already says.
- Failing a gate over its time budget; the budget warns only.
- Skipping checks by diff scope; `testing/FR-1172` already skips a run on
  a tree that passed.
- The step-count budget of `run-fewer-quieter-gates-within-a-budget`
  (`testing/FR-1051`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-027` to `gates/FR-029` (added).

## Metric

- Wall clock of `mix openspec.check --all` on `main` at load 30 or more:
  228 s MEASURED 2026-11-17; target 30 s or less, and no step over 5 s.
  Falsified by one run on that machine and load over either bound, or by a
  `budget:` line in its output.

## Impact

- gatehouse: `Gatehouse.Step` gains `budget_s`; `Gatehouse.Gates` prints
  the budget lines.
- gatehouse_openspec: `Gatehouse.OpenSpec.SpecRefs` (glob matching,
  resolver memo), `Gatehouse.OpenSpec.ScenarioLinks` (definitions once per
  run), and whatever the profile of the other steps names.
- ops: `Ops.Gates` gives the `openspec_check` steps their budgets and runs
  the read-only ones side by side; `Mix.Tasks.Openspec.Check` runs them
  inside one memoized run and gets its outside-the-steps time down.
- docs: a row in `docs/agents/measurements.md`.
