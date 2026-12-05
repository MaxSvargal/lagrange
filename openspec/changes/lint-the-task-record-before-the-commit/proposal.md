## Why

The owner's rule (2026-12-04, translated): "Checks do not slow down later work in ANY way." On 217 over 24 h, 23 of the 33 red per-task checks failed only on steps that read text: task_ledger, source_rules, gate_tree, text, format or proposal_checks. They cost 23,533 s of slot time (6.5 h), each after a full precommit (median 617 s for a red). The failing-step counts over all reds were task_ledger (`ops/lib/gates.ex:1022`) 22, source_rules 21, package_surface 10. Review `docs/harvest/async-checks-review-2026-12-04.md`, section 3.

## What Changes

- **The text steps run before the commit (`coding-loop/FR-2029`).** Before it commits a task, the loop runs task_ledger, source_rules, gate_tree, text and format on the turn's changed files only, in the slot, with a 10 s bound. A finding goes back to the same turn at once, as a repair prompt, before the task commit exists.
- **The loop fills what it knows.** The task record lines the ledger asks for that the turn's own events hold (the scenario ids the turn's tests name, the files changed) are written by the loop, not asked of the coder.
- The full check of `check-each-task-commit-off-the-slot` still runs on the commit; this only moves the text steps in front of it.

## Non-Goals

- Changing what any step checks.
- Steps that compile or run tests.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2029` added.

## Consumers

- Every loop host running `mix lagrange.loop`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2438` `preformat/3` is where the turn's files are already formatted), the gate step list of `ops/lib/gates.ex` read by name.
