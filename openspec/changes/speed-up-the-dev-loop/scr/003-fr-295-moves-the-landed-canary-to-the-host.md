# SCR-003: tasks 6.1 to 6.3 and `testing/FR-295/S5` to `S7` are superseded by `run-the-product-canary-after-the-landing`

Status: accepted

## Trigger

Signature: contradiction
Criterion: `testing/FR-295`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

Tasks 6.1 to 6.3 and scenarios `testing/FR-295/S5` (no blocking product, no wait), `S6` (the run waits for the push to land) and `S7` (the next push gate prints the last result) describe a Mac-side run after the push, started by `.githooks/pre-push` through `mix lagrange.canary --after-push`. That hook is a protected path and its patch was never applied, so the marker the code reads is absent and the push gate builds every product. MEASURED 2026-11-17, train `land-1117c`: the `canary` step took 4237 s.

## Why the loop cannot satisfy it

The after-push run cannot start without a person applying the hook patch, and the owner decided on 2026-11-17 to run the product canary on dev1 after a landing instead (`run-the-product-canary-after-the-landing`, `deployment/FR-418`, `deployment/FR-419`). That change deletes `Ops.Canary.after_push/3`, `print_last/1` and `--after-push`, which tasks 6.2 and 6.3 added.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): withdraw tasks 6.1 to 6.3 as superseded, and the scenarios `testing/FR-295/S5`, `S6` and `S7` with them. Keep scenario `S4` and the blocking filter of task 6.1, which the new change keeps. Its `testing/FR-295` block replaces this change's block at archive; this change's other requirements are untouched.

Option B: keep the tasks and add the host run beside the Mac run. It leaves two runs of the same builds and a hook nobody installs.

## Behavior change?

**YES**

The run after a push moves from the Mac to dev1, and the push gate stops printing the last landed canary line.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md: the `testing/FR-295` block drops the hook-started run and the printed last result, and scenarios `S5` to `S7`
- [x] contract.yaml: rows `testing/FR-295/S5` to `S7` removed
- [x] tasks.md: tasks 6.1 to 6.3 withdrawn, a note kept
- [ ] proposal.md and design.md: none; their canary text stays as history of the first reading

## Alternatives considered

Option B above, rejected for the double run.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: Accepted as proposed, Option A. The owner agreed on 2026-11-17 to move the product canary out of `mix prepush` into a run on dev1 after the landing (`run-the-product-canary-after-the-landing`), after the `canary` step took 4237 s on the Mac, MEASURED 2026-11-17, train `land-1117c`. The hook patch that would have started the Mac run was never applied. Applied to `specs/testing/spec.md`, `contract.yaml` and `tasks.md`.
