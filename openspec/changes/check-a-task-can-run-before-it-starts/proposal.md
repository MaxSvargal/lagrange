## Why

A loop run learns that a task cannot be done on its host only when the agent reaches it and parks it, and it asks the owner its questions one at a time as it reaches them (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:76`). On host 217 two of three test runs ended `waiting` on a task whose definition of done the host could never meet (MEASURED, 2026-11-20).

## Evidence

- 2026-11-20, host 217, Lagrange `keep-members-pages-behind-sign-in`: precommit green, then task 2.1 parked because its oracle, "the rendered test exits 0", needs a generated app harness the loop account does not have; the run ended `waiting`, exit 10.
- Same day, Axonn `quiet-the-build-chat`: task 1.3 parked because it needs two recorded build runs, which no loop worktree has; the run went on to 5.1 and ended `waiting`, exit 10.
- Neither run told the operator at launch; both facts were readable from `tasks.md` and the host before the first turn.
- MEASURED 2026-11-25 on 130.17.17.61 (lane loopaudit-1125, catalogue row C7; loop database read only): in the 7 days before, 81 Lagrange and 45 RESHER asks were spec gaps: a task run before the tasks it builds on landed, or, this change's kind, a task whose oracle needs a host, a recording, a dated window or a person the run does not have (for example `close-the-sign-in-leftovers` 2.3 needs GitHub access to the Axonn and Reelsberry repositories; `keep-one-copy-of-the-tooling` 2.4 needs a Reelsberry checkout; a task that "may only run after 2026-12-31"). 78 were closed by a hand answer; Lagrange median open 606 min; 25 still open.

## What Changes

- Before its first task, `mix lagrange.loop run` reads each open task's definition of done and names the tasks whose oracle needs something the host lacks (a harness, recordings, a signed-in service, a person), so the operator sees the expected parks at launch (`coding-loop/FR-567`).
- The questions those tasks will ask the owner are put to the owner together at launch, and the answers are written into the change, so the run does not park on them later (`coding-loop/FR-568`).

## Non-Goals

- Changing what counts as a park, or when a run ends `waiting`.
- Running the oracle at launch; preflight reads it and checks the host for what it names.

## Impact

`packages/lagrange_loop` (run start, task reading, ask recording).

## Consumers

- Lagrange's own loop, on a change whose task needs a generated app: the launch names task 2.1 before the run spends turns reaching it (`packages/lagrange_loop/lib/lagrange/loop/gc.ex`).
  Cost: one read of `tasks.md` and the host per run start.
  Escape hatch: `--no-preflight` starts the run as now.
- Axonn, on a change whose task needs recorded runs: the launch names task 1.3 and asks for the recordings once (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`).
  Cost: a question at launch the owner may not answer then; the run still starts.
  Escape hatch: the same.
