## Why

On 2026-11-30 train286-1130 of the land queue on dev2 waited more than three
hours at "coder session started": its rehearsal set started a real coder turn
(`lagrange-rehearse-90ec5655` under dev1), and dev1's agent account was at its
weekly limit, so the turn never ran and every Lagrange train behind it stood
still. The same real turn sits in four more places on the landing path:

- the `loop.rehearsal` gate step fails a diff until a real turn has written a
  record (`coding-loop/FR-246`, `ops/lib/gates.ex` at `lagrange@c5bd47342e:ops/lib/gates.ex:981`);
- `mix lagrange.land` and the batch land rehearse stale records before their
  gates (`coding-loop/FR-266`, `coding-loop/FR-351`);
- the loop's finish rehearses a loop change itself (`coding-loop/FR-252`,
  `coding-loop/FR-288`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex`);
- the host prepush derive runs `mix lagrange.loop rehearse --stale`
  (`coding-loop/FR-389`) and trainq computes and rehearses a set per train.

The owner, 2026-11-30: tests that need a real LLM run separately and are off by
default; disable the test or replace the call with a fixture, do not add a
switch. See `## Evidence` in the design.

## What Changes

- New `coding-loop/FR-1972`: no gate, land, finish, host prepush or train
  starts a real agent turn.
- `coding-loop/FR-246` keeps only the command `mix lagrange.loop rehearse` and
  its record; the `loop.rehearsal` gate step and its scopes go.
- `coding-loop/FR-351` keeps several changes and `--stale` in one turn; the
  land's rehearsal phase goes.
- Removed: `coding-loop/FR-266`, `coding-loop/FR-288`, `coding-loop/FR-360`,
  `coding-loop/FR-252` (landing).
- The host prepush derive keeps the baseline drop only; trainq's rehearsal set
  is empty at once and its rehearsal code is gone.
- SCR-003 of `derive-gate-records-on-the-proven-tree` and of
  `keep-one-train-in-flight` take the rehearsal out of those open changes.
- Dropped as moot (their subject is the removed step or train set):
  `answer-an-empty-rehearsal-set-from-the-diff`,
  `judge-a-merge-by-the-lanes-own-changes`,
  `rehearse-only-the-changes-a-lane-edits`,
  `rehearse-only-the-changes-whose-own-commits-touch-the-accounting`.

## Non-Goals

- The real-turn check itself stays: `mix lagrange.loop rehearse CHANGE` run by
  a person, and `coding-loop/FR-246/S3` in the `integration_cli` tier, which
  the default test run excludes.
- The step name `loop.rehearsal` stays as a stub name in Gatehouse's own tests
  and in the example of `testing/FR-1235`; those run no turn.

## Metric

- Trains, lands and host prepushes that wait on an agent account: 0 (was:
  train286 held 3 h on 2026-11-30).
- Calls of `mix lagrange.loop rehearse` in the land, finish, prepush and trainq
  sources: 0.

## Risks and decided questions

- A change to the loop's accounting files can land without a fresh real turn.
  Decided by the owner (2026-11-30): such a check runs apart, off by default;
  the fake agent CLIs of the loop's tests cover the accounting logic.

## Capabilities

### New Capabilities

### Modified Capabilities

- `coding-loop`: FR-1972 added, FR-246 and FR-351 narrowed.
- `landing`: FR-266, FR-288, FR-360 and FR-252 removed.

## Impact

`ops/lib/gates.ex`, `ops/lib/land.ex`, `ops/lib/land_batch.ex`,
`ops/lib/loop_rehearsal.ex` (deleted), `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, the role files
`lagrange-prepush` and `lagrange-trainq`, and their tests.

## Consumers

The loop's trains, lands and finishes on dev1 and dev2, and the 178 gates.
