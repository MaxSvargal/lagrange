# SCR-006: a flake no run reproduces is quarantined though it passes

Status: accepted

## Trigger

Signature: flake-not-reproduced
Criterion: design.md D4, and tasks.md tasks 2.1, 2.2, 2.3, 3.2, 3.3, 3.4 and 3.5 (their "Verify as above")
Iterations affected: 2
Cost to date on this criterion: $0.00

## Current text

> ### D4. A flake not fixed in one session is quarantined with its evidence
>
> When a task cannot find the cause in one session, it tags the test
> `@tag quarantine: "<owner> until <date>"` [...] and leaves the task open.

## Why the loop cannot satisfy it

Each of the seven files passed 20 of 20 under `mix gatehouse.flake` on
`main` (`docs/measurements/2026.md`, "From the load flakes"), and no
hypothesis survived:

- H1 (2.1): refuted by its injection. With a 200 ms pause before the
  listener's `send/2` in `test/support/postings.ex`, the file passed 4
  of 4: the listener runs inside `perform_job/2` in the test process, so
  the message is in the mailbox before the assertion reads it.
- H3 (2.2): refuted by reading. `AshOban.Test.schedule_and_run_triggers`
  drains in the calling process (`Oban.Queue.Drainer`), the trigger's
  timeout is `:infinity`, and the expiry filter's `now()` is the
  application clock that `backdate!` set 60 s behind.
- H4 (2.3): refuted by its injection. With `LAGRANGE_TEST_POOL_SIZE=2`
  the property passed its 12 cases in 23.1 s: takers past the pool wait
  in the queue (`queue_target` 5 s) and none fails.
- H5 (3.2), H6 (3.3), H7 (3.4): not reproduced at `--load 2` or `0.5`;
  3.2's gate runs already use one-step fixtures.
- H8 (3.5): refuted by reading. The `--json` case reads
  `Mix.Shell.Process` messages sent to its own process, which no
  neighbour's standard output reaches.

D4 then quarantines seven tests that pass, which takes them out of the
gate's selection and leaves seven tasks open with nothing to do. That
weakens the gate the change exists to make honest.

## Fault layer

Plan

## Proposed replacement

> ### D4. A flake not fixed in one session is quarantined with its evidence
>
> When a task reproduces the flake but cannot find the cause in one
> session, it tags the test `@tag quarantine: "<owner> until <date>"` as
> `gatehouse.quarantine --check` requires, writes the harness output and
> the refuted hypotheses under the task, and leaves the task open. When
> 20 runs at `--load 2` on `main` pass and the task's injection or
> reading refutes the hypothesis, the task is ticked with the
> `MEASURED` row and the refutation, and the test stays in the gate; a
> later failure in the flake-rate record reopens it as a new task.

## Behavior change?

**NO**

No product or framework behaviour; only when a task of this change is
closed.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] design.md (D4 as above)
- [x] tasks.md (tick 2.1, 2.2, 2.3, 3.2, 3.3, 3.4 and 3.5 with their rows and refutations)
- [ ] contract.yaml
- [ ] specs

## Alternatives considered

- Quarantine as D4 says: rejected, it hides seven passing tests from the
  gate and keeps tasks open that no session can close.
- Raise each test's timeout: refused by D3.

## Decision

By: person (~/.claude/standing-permissions.md item 13)
Date: 2026-11-19
Rationale: accepted as proposed. A flake no run reproduces is ticked with
its MEASURED row and the refutation, and only a reproduced flake is
quarantined. Applied to the change's design.md D4 and tasks 2.1 to 3.3.
