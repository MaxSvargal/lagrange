## Why

`Gatehouse.SourceRules.TestIntegrity`
(`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`)
blocks an agent's diff that loses assertions in a test file or changes an
existing test file with no implementation file (`verification/FR-1002`).
The loop then ends the run `refused` (exit 16, "refused for gaming",
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:68`). A change
whose approved tasks are to edit tests (shorten a test setup, check a
layer once, translate test comments) can never pass: every task is
refused for doing what the person approved.

The approved `let-an-agent-rewrite-a-test-under-review`
(`verification/FR-1044`, no task ticked) lets an agent name each
rewritten file in a `Test-Rewrite:` trailer. That is the agent declaring
its own exception at commit time. This change adds the declaration the
person already approved: the change's own tasks and contract.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
(table `task_runs`) and the watch journals:

- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting.
- All 4 refusals read "refused for gaming: test_integrity, precommit",
  on changes whose own tasks are to edit tests:
  `184-shorten-resource-skeletons-and-test-setup` tasks 3.4 and 4.4,
  `208-check-each-layer-once` task 1.2, and
  `193-translate-code-and-docs-to-english` task 4.3.
- 7 stalls read "the turn moved no line"; a refused precommit leaves the
  next turn with nothing it may change.

## What Changes

- **A change declares the tests it edits (`verification/FR-1389`).** A
  test file is declared for a task when the task's text names its path or
  a glob that matches it, when the change's `contract.yaml` names it as a
  scenario's `test:`, or when the change's `.openspec.yaml` sets
  `test_edits: [GLOBS]`. The declaration is read from the change on the
  base, never from the diff under check. For an agent's diff in a loop or
  lane of that change, the change named by the `Change:` trailer or the
  branch `loop/<change>/<run>`, a finding on a declared file is reported,
  not blocking, and opens the review item of `verification/FR-1044` as a
  `Test-Rewrite:` trailer naming the task would.
- **Undeclared weakening still blocks (`verification/FR-1390`).** A
  finding on a test file the change does not declare blocks as
  `verification/FR-1002` says, and the loop's refusal names the file and
  the declaration that would cover it, so the fix is an SCR to the
  change, not a rewrite of the gate. A diff with no change to read is
  judged as today.

## Non-Goals

- Letting an agent declare its own exception in the diff: the change is
  read from the base.
- The review verdict of `verification/FR-1044`; reused as it is.
- Weakening the rule for a person's or an unset actor's commit.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1389` and `verification/FR-1390`
  (added).

## Metric

- Loop runs refused by `test_integrity` on a file their change declares,
  per 72 h: 4 on RESHER on 2026-11-21. Target 0.
- Refusals on undeclared files: no baseline; reported, never a target.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity` (the declaration
  read), `Gatehouse.Base` (reading the change on the base).
- `gatehouse_openspec`: a reader of a change's declared test files.
- `lagrange_loop`: the refusal text names the declaration.
