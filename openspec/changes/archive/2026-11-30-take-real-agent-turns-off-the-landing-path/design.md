## Context

A real agent turn needs a signed-in CLI account with quota left. Gates and
landings that start one depend on an outside service they do not control: on
2026-11-30 a train hung for hours because dev1's account was at its weekly limit.

## Best practices applied

1. Hermetic gates: a CI gate, a land or a train SHALL NOT call a paid or
   rate-limited outside service; its result depends on the tree alone.
2. Remove a wrong mechanism, do not add a switch to it: an environment flag
   that turns the turn off leaves a path that fails again when it is set
   wrong, and a knob the owner must remember.
3. Fixtures and test doubles for logic: the loop's tests already run fake
   agent CLIs; the accounting logic stays covered by them.
4. Real-provider checks in their own tier, off by default: the
   `integration_cli` tier (`coding-loop/FR-246/S3`) runs only on request.
5. Delete dead code with its callers: trainq's rehearsal set, shortcut, remote
   step and collection code go, not only their entry point.

## Decisions

- D1. Delete the `loop.rehearsal` step and `Ops.LoopRehearsal`; keep
  `Lagrange.Loop.Rehearsal` for the manual command and its records.
- D2. `mix lagrange.land` and the batch land keep stale records as they are
  and land; no rehearsal commit.
- D3. The finish gate runs without a rehearsal retry.
- D4. The host prepush derive keeps `mix gatehouse.surface --drop-stale`.
- D5. trainq's `start_rehset` writes an empty set at once; every
  `start_rehearse` call site gates directly.
- D6. The open changes whose subject was the step or the train set are
  dropped; the two open changes that also carry other work get SCR-003.

## Evidence

- dev2 `~/orch/trainq/events.log`, 2026-11-30: train286-1130 in flight with
  `rehearse.pid` alive for 6 h 07 min, unit `lagrange-rehearse-90ec5655` at
  "coder session started".
- Owner, 2026-11-30: "tests that need a real LLM run separately and are off by
  default"; "why a key, when the test itself can be turned off or the call
  replaced by a fixture".

## Reuse record (Principle XI)

Nothing new is built; code is removed.
