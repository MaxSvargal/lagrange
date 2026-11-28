## Context

The runner closes a task when its check passes and its closing note
validates (`coding-loop/FR-145`, `coder-sessions`). A coder that finds its
task cannot be done is told to set `blocked` (`coding-loop/FR-234`), and a
change with a waiting run is held (`coding-loop/FR-363`). An answer resumes
one parked run (`Runner.answer/4`). Each rule is sound alone; together they
let two approved changes look converged while nothing reached `main`.

## Evidence

MEASURED 2026-11-23, read only on 130.17.17.61 as `dev2`, using
`sudo -n /usr/local/bin/lagrange-as dev1`, `psql -d lagrange_loop_dev1`
(tables `loops`, `task_runs`, `events`, `items`) and the gate logs under
`/home/dev1/loops/_loop/gates/`. Line numbers are on `main` d964824a6.

- Loop 68d496e0 (`declare-invariants-once`): event 477 parks 1.1
  `blocked: task 1.1: - The test file has never run.` Events 542, 564, 583,
  609, 630, 653 and 690 close 2.1, 2.2, 2.3, 3.1, 3.2, 4.1 and 5.1, each
  turn with `"edited": false` and a note beginning "I changed nothing";
  the 2.3 note asks to "Stop the loop on `declare-invariants-once`" and
  revert the ticks. Commits 49b98296e, 326b09954, 56c8b9cf5, 5dfab848a,
  cda15cda4, eb7fdad1d and 14ca41e70 each change one line of `tasks.md`.
  Event 691 `loop_ended` outcome `waiting`. Event 3325 answers 1.1 on
  2026-11-14; event 3374 closes it (commit 7a31ba9d6). No later event; the
  `loops` row still reads `waiting`. The close is
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2214`; the answer
  path is `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3049` to
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3126`.
- Loop 765c2128 (`make-the-test-kits-catch-a-products-faults`): events 372
  and 795 stall 1.1 and 1.2 with `one finding failed three times:
  {"test/gates/group_kill_test.exs", ""}`. Gate log
  `765c2128-precommit-59013d3.log` shows three `ExUnit.TimeoutError`s
  after 60000 ms in `tree_guards` (`test/gates/group_kill_test.exs:452`,
  `test/gates/local_play_test.exs:108`,
  `test/promoted/extract_the_design_libraries/design_libraries_test.exs:70`)
  at load about 50 on 16 cores. The key is built at
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2256`.
- Event 1712 parks 3.2 (run bc1cd719) `blocked: task 3.2: ... seed!/3 is
  task 3.1 and assert_tenant_required/2 is` task 1.3; event 18422 parks it
  again on 2026-11-22 after the answer "make no edit and end the turn".
  Loop 5f397e87 (2026-11-22 19:29) records event 19011 `held` 3.2 "waits
  on bc1cd719" and event 19012 `loop_ended` `waiting` 0.4 s later. Item
  8a5f1a74 is open. The hold is
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:520`.
- Task 1.3's own code (`assert_tenant_required/2` and its test) is kept as
  `refs/loop/509b5938/1.3` in `/home/dev1/loops/lagrange`; its rerun
  stalled "the turn moved no line" (event 15296).

## Goals / Non-Goals

Goals: a tick means the turn moved the tree or the task needs no edit; an
environmental timeout is not a task's repeated finding; an answer that
finishes a change lands it; a blocked task never holds the tasks it waits
for. Non-goals: as in the proposal.

## Decisions

### D1. A close needs a moved tree (`coding-loop/FR-813`)

Before `close/6`, the runner compares the turn's `edited` figure and the
tree with the one the task started on. When neither moved and the task is
not `{no-behavior:}` and does not begin `Run `, it parks with
`blocked: task ID: the turn changed nothing: FIRST LINE OF done`.
Alternative: close and flag the tick. Rejected: the flag is what the seven
notes already were, and nobody read them.

### D2. Key a finding by file, line and message (`coding-loop/FR-814`)

The ladder keys by `{file, line, message}`. A finding whose message is
empty and whose file the change's diff against its base does not touch is
treated as the machine's: the run parks with the `machine/2` ask, as an
environment red does. Alternative: drop empty findings. Rejected: a real
timeout in the change's own test must still count.

### D3. An answer that ends a change finishes it (`coding-loop/FR-815`)

After `answered/4` converges a task, the runner reads the change's
`tasks.md`; when every task is ticked it calls `finish/3` with the
answered change and records `loop_ended` with the outcome on the run's
loop. Alternative: let the watch start a new loop. Rejected: a new loop
starts from `main`, where none of the branch's ticks are.

### D4. A blocked run yields to the tasks it names (`coding-loop/FR-816`)

`hold_parked/3` reads the waiting run's ask. When it begins `blocked:`
and names `task N` for open tasks of the same change, those tasks are not
held; the change is held from the waiting task on. When the named tasks
have converged, the runner answers the run `the tasks it names converged:
N, M` and lets it run. This narrows `coding-loop/FR-363` for one ask
shape; FR-363's scenarios hold unchanged.

## Risks / Trade-offs

- D1 parks a task whose work an earlier task already did; the answer
  `{no-behavior:}` or a person's tick settles it.
- D4 reads task numbers from free text; a note that names no number keeps
  today's hold.

## Open Questions

- Should D4 also apply to a `stalled` run's ask? Options: no (stalled runs
  already hold nothing), or yes. Recommendation: no.
