# SCR-001: the recorder durations flake has no task in this change

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: repeat-gap
Criterion: tasks.md section 3 (gatehouse flakes)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Section 3 of `tasks.md` lists eight gatehouse flakes (3.1 to 3.8). None
> names `packages/gatehouse/test/gatehouse/tests/durations_test.exs`.

## Why the loop cannot satisfy it

The orchestrator reported a ninth flake on 2026-11-06: in a full
`gatehouse` run on `lane/speed` at `6afde170f`, at a load average of about
80, `Gatehouse.Tests.DurationsTest` "the recorder times every file whose
tests passed, machine_global ones too" failed once. It passed alone and over
30 repeats. No task of this change covers it, so its fix and its `MEASURED`
row have no task to be recorded under.

What this lane found, by the section 2 method:

- Reproduce: `mix gatehouse.flake packages/gatehouse/test/gatehouse/tests/durations_test.exs --repeat 20 --load 2` passed 20 of 20 on the base (MEASURED 2026-11-06, 14 schedulers, 1-minute load 30 to 99). Five side-by-side pairs of the file under one seed each also passed.
- Hypothesis H10: the test waits for the recorder with `:sys.get_state/1`, whose call times out after 5 s. The recorder writes its files in `handle_cast({:suite_finished, _}, _)`, so a run whose file I/O stalls for 5 s fails the test with an exit, not an assertion.
- Injection: a 5.5 s pause at the top of `Gatehouse.Tests.Recorder.finish/1` fails the test with `** (exit) exited in: :sys.get_state(...) ** (EXIT) time out` in one run.
- Fix at the cause: the test, and the two other recorder tests that used the same wait (`durations_test.exs` "a file whose every test was excluded..." and `quarantine_test.exs`), wait with `GenServer.stop/1`, which returns once the recorder has handled every cast before it and stopped. The third test of `durations_test.exs` already did. No timeout was widened: the wait is on the recorder's own end, bounded by the test's timeout. With the same 5.5 s injection all 16 tests of the two files pass.
- Verify: `mix gatehouse.flake packages/gatehouse/test/gatehouse/tests/durations_test.exs --repeat 20 --load 2` passed 20 of 20 after the fix (MEASURED 2026-11-06, 14 schedulers, 1-minute load 52 to 121).

A second cause of the same symptom remains possible: two runs of the
`gatehouse` suite in one checkout share ExUnit's fixed `:tmp_dir` paths
(H9). That one is closed for `gatehouse` by moving its `:tmp_dir` tests to
`Gatehouse.Tests.TmpDir.run/0`, which task 3.7 needs anyway.

## Fault layer

Plan

The change's task list is the plan for which flakes it fixes; it lacks this
one. The code fix itself is Code layer and is done.

## Proposed replacement

> - [ ] 3.9 `packages/gatehouse/test/gatehouse/tests/durations_test.exs` "the recorder times every file whose tests passed, machine_global ones too", hypothesis H10 (a `:sys.get_state/1` wait with its 5 s call timeout after the recorder's file writes). Injection to try: a 5.5 s pause at the top of `Gatehouse.Tests.Recorder.finish/1`. The fix waits on the recorder's end with `GenServer.stop/1`. Verify as above.

## Behavior change?

**NO**

The fix touches tests only; `Gatehouse.Tests.Recorder` is unchanged.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [x] tasks.md (add 3.9 as above, ticked with the evidence above)
- [ ] tests for <criterion ids>

## Alternatives considered

- Pass `:infinity` to `:sys.get_state/2`: the same wait, but it reads as a
  widened timeout, which this change refuses.
- Open a separate change for the one flake: rejected, because this change
  owns the method, the harness and the `MEASURED` rows for every load flake.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; no task names durations_test.exs and the GenServer.stop/1 fix is on main, so task 3.9 records H10 with its evidence; it is left open for a repeat of the harness run on the current base rather than ticked by this edit.
