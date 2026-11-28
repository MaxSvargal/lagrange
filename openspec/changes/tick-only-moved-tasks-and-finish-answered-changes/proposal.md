## Why

Two approved priority 1 changes, `declare-invariants-once` and
`make-the-test-kits-catch-a-products-faults`, sat for ten days with 0 tasks
ticked on `main` while their loops reported converged tasks. RESHER's
`207-move-tests-onto-lagrange-test-kit` groups 4 to 6 wait on both. Four
runner rules stopped them; each is on `main` today.

1. **A turn that changed nothing closes its task.** After a check passes
   and the closing note validates, the runner closes and ticks the task
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2214`, the tick at
   `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2383`). The turn's
   `edited` figure is computed
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2122`) and not read
   there. On 2026-11-13 loop 68d496e0 ran tasks 2.1 to 5.1 of
   `declare-invariants-once` on a tree without task 1.1's code; each coder
   wrote "I changed nothing", the unchanged tree passed, and seven commits
   ticked seven tasks with no code and no test.
2. **One timeout counts as one repeated finding.** The repair ladder keys
   a finding by file and message
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2256`) and stalls a
   task whose key failed three times
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2261`). An ExUnit
   timeout has an empty message, so three `tree_guards` timeouts at load 50
   in a file the change does not touch stalled tasks 1.1 and 1.2 of
   `make-the-test-kits-catch-a-products-faults` as
   `{"test/gates/group_kill_test.exs", ""}`.
3. **An answer that converges the last task never lands the change.**
   `Runner.answer/4` closes the answered task and returns
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3049`,
   `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3121`); the finish
   gate and landing (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:582`)
   run only from a run (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:443`).
   Loop 68d496e0 has read `waiting` since its last task converged on
   2026-11-14, and its branch never left dev1's clone.
4. **A blocked ask that names earlier tasks of its change holds them
   forever.** `coding-loop/FR-363` holds a whole change while any run of it
   waits (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:520`,
   `packages/lagrange_loop/lib/lagrange/loop/runner.ex:529`). Task 3.2 of
   `make-the-test-kits-catch-a-products-faults` parked
   `blocked: ... needs seed!/3 (task 3.1) and assert_tenant_required/2
   (task 1.3)`; loop 5f397e87 then held the change on that run and ended
   two seconds after its start, so task 1.3, the one that would lift the
   block, can never run.

## What Changes

- **`coding-loop/FR-813`: a turn that moved nothing closes no task.** A
  coder turn that edited nothing and left the tree as it began closes its
  task only when the task carries `{no-behavior:}` or is a gate task
  (its text begins `Run `). Otherwise the run parks with
  `blocked: task ID: the turn changed nothing` and the note's first line.
- **`coding-loop/FR-814`: a finding is keyed by its file, line and
  message.** A finding with an empty message is keyed by its file and line,
  and a timeout in a file the change's diff does not touch parks the run as
  the machine's, not as the task's repeated finding.
- **`coding-loop/FR-815`: an answer that converges a change's last open task
  finishes the change.** It runs the change's finish gate and landing as a
  run does, and the loop records `loop_ended` with the outcome.
- **`coding-loop/FR-816`: a blocked ask naming earlier open tasks yields to
  them.** When a waiting run's `blocked` ask names open tasks of its own
  change (`task N`), the hold of `coding-loop/FR-363` covers the waiting
  task and the tasks after it, not the named ones; when every named task
  has converged the runner answers the run with that fact.

## Non-Goals

- Ending a no-edit turn early and naming its cause:
  `coding-loop/FR-782` (approved
  `name-each-repositorys-mirror-once-and-end-empty-turns`).
- Rerunning a gate red at high load: approved
  `act-on-every-red-verdict-at-once`.
- Landing a stalled loop's converged tasks: a person carries them, as
  `land/kit-1123` did on 2026-11-23.

## Impact

- App: lagrange_loop. `Lagrange.Loop.Runner` (close, ladder, answer and
  hold), and its tests.
- No data migration; no change to a stored shape.

## Consumers

- The Lagrange and RESHER loops on `dev1`, through every code loop run and
  every `answer`. Cost: a task a turn did not move parks instead of
  closing, so a person sees one more ask where a hollow tick was. Escape
  hatch: `{no-behavior: reason}` on a task that needs no edit.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Ticks committed by a turn that changed nothing, on a behaviour task | 7 of 8 ticks of loop 68d496e0 (MEASURED 2026-11-23) | 0 |
| Loops whose last open task converged by an answer and that still read `waiting` | 1, loop 68d496e0, 9 days (MEASURED 2026-11-23) | 0 |
| Changes held by a `blocked` run that names an open earlier task of its own change | 1, loop 5f397e87 (MEASURED 2026-11-23) | 0 |
