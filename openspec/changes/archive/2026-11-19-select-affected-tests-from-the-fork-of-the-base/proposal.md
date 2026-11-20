## Why

`mix gatehouse.affected --since REF` selects every test whose closure holds
a file changed between the tip of `REF` and the working tree
(`packages/gatehouse/lib/mix/tasks/gatehouse.affected.ex:8`). `since/2`
diffs against `REF` itself (`git diff --name-only --no-renames REF`,
`packages/gatehouse/lib/gatehouse/tests/affected.ex:276`) and hands the same
`REF` to the closure as the base whose function hashes a changed file is
compared with (`packages/gatehouse/lib/gatehouse/tests/affected.ex:288`). On
a loop branch whose base moved on after the branch was cut, the diff holds
every commit the base gained since, reversed: the run selects tests for work
that is not the branch's, and in `node` mode it compares functions with a
tree the branch never held.

Every other diff check already starts from the fork:
`Gatehouse.Base.fork/2` returns the commit where HEAD left the base, with
the base's upstream and `MERGE_HEAD` counted
(`packages/gatehouse/lib/gatehouse/base.ex:496`), and
`Gatehouse.Base.resolve/1` names the base from `--base`, `GATEHOUSE_BASE`,
the `base:` setting or `main` (`packages/gatehouse/lib/gatehouse/base.ex:41`).
The loop runs each gate with `--base` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:91`).
The affected selection is the one diff consumer that takes a bare ref.

RESHER's change 203 wants its `mix precommit` to run the tests the lane's
diff reaches instead of `test --stale`, which runs the whole suite (5227
tests, 3120 s) in each fresh loop worktree
(`resher@487d6c112:openspec/changes/203-pick-precommit-tests-by-the-diff/design.md:5`).
A product's `precommit` is a static mix alias: it cannot compute the fork,
and the owner's rule is that a product adds no tooling of its own
(`resher@487d6c112:openspec/changes/203-pick-precommit-tests-by-the-diff/design.md:52`).
The platform has to offer the fork as a flag.

A missing ref is no better today: `since/2`'s git helper matches on exit
status 0 (`packages/gatehouse/lib/gatehouse/tests/affected.ex:292`), so a
base the checkout does not hold ends the run with a `MatchError` instead of
a reason.

## What Changes

- **`mix gatehouse.affected --since-base`** (`testing/FR-1374`, added).
  The base is `Gatehouse.Base.ref/1`, the fork is `Gatehouse.Base.fork/2`.
  With a fork, the task selects by the diff from the fork, untracked files
  included, and gives the fork to the closure as its base. It prints one line
  `base: <base> (fork <sha>)` before the count line it already prints. It
  composes with `--dry-run`, `--explain`, `--part` and `--gate` as `--since`
  does.
- **No fork runs everything** (`testing/FR-1375`, added). When the base ref
  is missing, or HEAD shares no commit with it, the task prints
  `base: <base>, no fork: <reason>` and selects every test file, each with
  the cause `no fork`. The run records passes as a full selection does.
- **One diff source at a time** (`testing/FR-1376`, added). `--since` and
  `--since-base` together stop with a usage error that names both flags and
  runs nothing.

## Non-Goals

- Changing `--since REF`. It keeps diffing against the tip of `REF`; a
  caller that wants the tip still has it.
- Changing the prepush step `:"test.affected"`
  (`packages/gatehouse/lib/gatehouse/steps.ex:81`, in `@product_prepush` at
  `packages/gatehouse/lib/gatehouse/preset.ex:23`). It selects by the pass
  store and passes no diff flag. Moving a product's precommit onto
  `Gatehouse.Steps` is RESHER change 183's step, not this one.
- A `--base REF` flag on `mix gatehouse.affected`. The base comes from
  `Gatehouse.Base.resolve/1`, so the loop's `--base`, a product's
  `GATEHOUSE_BASE` and `.gatehouse.exs` all reach it the way they reach
  every other diff check (design D2).
- Making `Gatehouse.Base` public. Products call the flag, not the module.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1374` (`--since-base` selects by the diff from
  the base's fork), `testing/FR-1375` (no fork runs every test with the
  reason) and `testing/FR-1376` (`--since` and `--since-base` together are a
  usage error). `testing/FR-002` (the affected run by `--since`) is
  unchanged.

## Metric

- Tests selected only because of base commits after the fork: on a branch
  whose base gained a commit that touches a file one test reaches,
  `--since main` selects that test today; target 0 with `--since-base`,
  read from `--dry-run --explain`. Falsified by any selected line whose
  cause is a file only the base changed.
- RESHER's precommit test step on a typical lane diff: whole suite today
  (3120 s, MEASURED 2026-11-18 by RESHER change 203); its target, under ten
  minutes, is read by RESHER's task 5.1, not here.
- Lines added: about 40 of library code and 150 of tests, read from
  `git diff --stat` of the landing; budget 250.

## Impact

- gatehouse: `Gatehouse.Tests.Affected` (a new switch, the fork-based
  selection, the full fallback, the usage check) and the moduledoc of
  `Mix.Tasks.Gatehouse.Affected`. `Gatehouse.Tests.Lanes.affected/2` passes
  its arguments through unchanged. No public signature changes.
- Tests: `packages/gatehouse/test/gatehouse/tests/affected_test.exs` and a
  new git-fixture test beside it.
- Products: RESHER's change 203 replaces `test --stale` with
  `gatehouse.affected --since-base` once its Lagrange pin holds this change.
