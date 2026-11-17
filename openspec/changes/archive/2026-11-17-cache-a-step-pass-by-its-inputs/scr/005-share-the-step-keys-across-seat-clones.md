# SCR-005: the loop host's seat clones share the step key store

Status: accepted

Recommended: accept; add `-steps` to the stores of `deployment/FR-263` and to the lane gate's, with task 1.5 as below.

## Trigger

Signature: spec gap on the host
Criterion: `testing/FR-1186` ("recorded in the pass store under the repository's git common directory") against `deployment/FR-263`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`deployment/FR-263`: "Before it starts a run, `lagrange-prepush` SHALL make
`.git/lagrange-test-passes`, `-skipped`, `-failed`, `-durations` and
`-steady` of the chosen seat clone symlinks to the same-named entries under
`PREPUSH_PASSES`".

## Why the loop cannot satisfy it

On loop host dev1 each prepush seat is its own clone, not a worktree
(`lagrange_loop_prepush_seats: 2`), and `lagrange-lane-gate` runs in clones
of its own too. `Gatehouse.StepKey.store/1` puts the keys in
`.git/lagrange-test-steps`, which neither helper links (read on 2026-11-17 in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`
line 229 and `lagrange-lane-gate` line 126). A pass a prepush records in seat
1 is not seen by a prepush in seat 2, nor by a lane gate, so on the host,
where the prepushes run, a key crosses runs only when they share a seat.

## Fault layer

Specs

## Proposed replacement

`deployment/FR-263`: "... make `.git/lagrange-test-passes`, `-skipped`,
`-failed`, `-durations`, `-steady` and `-steps` of the chosen seat clone
symlinks ..." (MODIFIED in this change's `specs/deployment/spec.md`).

tasks.md, new task:

- [ ] 1.5 Add `steps` to the stores of `deployment/FR-263/S2`'s test in `packages/lagrange_host/test/loop_host_prepush_test.exs` first; red while `lagrange-prepush` links five stores. Then add `steps` to the store list of `lagrange-prepush` and of `lagrange-lane-gate`. Verify `deployment/FR-263/S1` to `S3` and `packages/lagrange_host/test/loop_host_lane_gate_test.exs`. Oracle: a helper that links five stores fails S2 on `steps`.

## Behavior change?

**YES**

Step keys recorded in one seat clone are read in every other seat clone and
lane gate clone of the account.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (none; `deployment/FR-263/S2` keeps its test)
- [x] specs/deployment/spec.md, MODIFIED `deployment/FR-263`
- [x] tasks.md task 1.5

## Alternatives considered

- Point `StepKey.store/1` at `PREPUSH_PASSES` from the environment:
  rejected, the store would then follow a host variable that the lane gate
  names differently, where a link keeps one rule for every store.
- Leave it to the host: rejected, the prepushes the brief wants faster are
  the host's.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: Accepted as proposed. The prepushes the change speeds up run in separate seat clones, so the key store must be shared like the other pass stores.
