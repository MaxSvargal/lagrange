# SCR-003: the prepush `openspec.check` scope contradicts `testing/FR-1172`

Status: accepted

Recommended: accept option A; this change modifies `testing/FR-1172` so a prepush runs `openspec.check` without `--all`, and gives the process checks `paths:` and keys before S2 is tested.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: spec-spec-contradiction
Criterion: `testing/FR-1290/S2`
Iterations affected: 1 (task 2.2, lane `lane/speed-step-keys`, 2026-11-18)
Cost to date on this criterion: $0.00

## Current text

`testing/FR-1290` (this change, ADDED):

> A prepush SHALL run `openspec.check` without `--all`, so each of its
> checks that declares `paths:` is reported passed earlier on its
> `testing/FR-1186` content key and every check without `paths:` runs.

`testing/FR-1172` (approved, `openspec/specs/gates/spec.md`), not
modified by this change:

> `mix prepush` SHALL run `mix openspec.check --all`.

and its scenario S3: "**WHEN** `mix openspec.check --all` runs, as
`mix prepush` runs it". `ops/test/openspec_check_verdict_test.exs`
(`testing/FR-1172/S3`) asserts the prepush step's command is
`openspec.check --all`.

## Why the loop cannot satisfy it

1. The two approved texts require opposite command lines for the same
   step. Dropping `--all` turns `testing/FR-1172/S3` red, and an agent
   may not weaken that test or edit `openspec/specs/**`.
2. `testing/FR-1290/S2` assumes process checks that declare `paths:`.
   None does: every check of `Ops.Gates.list(:openspec_check)` is built
   by `spec_check/3`, which sets no `paths:`, and
   `Mix.Tasks.Openspec.Check` runs them through `Gatehouse.Gates.run/2`,
   which reads no `testing/FR-1186` key (only
   `Gatehouse.Gates.run_with_ledger/3` does). As written, S2 holds
   vacuously: no check is passed earlier, every check runs.

## Fault layer

Spec

## Proposed replacement

Option A (recommended):

- Add to this change a MODIFIED `testing/FR-1172` whose last sentence
  reads "`mix prepush` SHALL run `mix openspec.check`, and
  `mix prepush --all` SHALL run `mix openspec.check --all`", and whose S3
  reads "**WHEN** `mix openspec.check --all` runs, as `mix prepush --all`
  runs it".
- Add a task before 2.2: give each process check whose inputs are a set
  of globs its `paths:` (for example `change shape` and `change files`
  read `openspec/changes/**`), and have `Mix.Tasks.Openspec.Check` skip a
  check on its `testing/FR-1186` content key, as `run_with_ledger/3`
  does.

Option B: keep `testing/FR-1172` and drop the `openspec.check` half of
`testing/FR-1290` (its S2 and the check half of S3). The prepush then
keeps paying the whole check, about the 30 s budget of
`run_budget_s(:openspec_check)`, on every run.

## Behavior change?

**YES** (option A): a prepush no longer runs every process check over a
tree whose spec inputs it already passed; a broken change outside the
diff is still found by `mix prepush --all` and by the check whose paths
cover it.

## Blast radius

contained
Capabilities affected: testing, gates

## Downstream regeneration required

- [x] specs/gates/spec.md (`testing/FR-1172`, MODIFIED in this change)
- [x] specs/testing/spec.md (`testing/FR-1290/S2`, already as option A reads)
- [x] tasks.md (a task for check `paths:` and keys; task 2.2's split)
- [ ] `ops/test/openspec_check_verdict_test.exs` (`testing/FR-1172/S3`)

## Alternatives considered

- Option B above.
- Key the whole `openspec.check` step in the prepush on the tree
  verdict of `testing/FR-1172` alone. Rejected: a code lane changes the
  tree on every run, so the verdict never matches in a prepush.

## Decision

By: orchestrator (standing permission 13, on the owner's behalf)
Date: 2026-11-19
Rationale: option A, as recommended; logged in the orchestrator's decisions.tsv.
