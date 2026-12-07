## Context

`lagrange-green` (`deployment/FR-258`, `deployment/FR-295`,
`deployment/FR-1495`) starts `lagrange-prepush main SHA --nightly`, waits
on it and writes `lagrange-green-failed` and `lagrange-green-full` on any
non-zero exit. The requirements it relies on, at lagrange@152b076cc:

- `openspec/specs/deployment/spec.md:1236` (`deployment/FR-258`): on a
  failure, a refused start or a green that is not an ancestor, write the
  marker.
- `openspec/specs/deployment/spec.md:1338` (`deployment/FR-295`): each whole
  proof writes `passed` or `failed LOG` to `lagrange-green-full`.
- `openspec/specs/deployment/spec.md:1907` (`deployment/FR-1495`): an exit
  before the proof writes the marker.
- `openspec/specs/testing/spec.md:2042` (`testing/FR-1356`): the queue ends
  a run quiet for `hang_minutes` (30) with exit 124.
- `openspec/specs/loop-host/spec.md:355` (`deployment/FR-393`): one
  prepush per repository and branch.

None says what a 124 is to the proof. testing/FR-1239 to FR-1241,
testing/FR-1524 and deployment/FR-448 are not in `openspec/specs` at
152b076cc; they are cited only by open changes and code comments.

## Evidence

- `/home/gate/.local/state/gatehouse/queue-47047/1796582834897742-3325.json`
  (read 2026-12-06 on 178): `"state":"ended"`, `"exit":124`,
  `"ended_by":"hang"`, `"hung":true`, `"quiet_ms":1806622`,
  `"hang_ms":1800000`, `"timeout_ms":null`, `"enqueued":1796582834897872`
  (21:47:14 +03), `"admitted":1796582995476369` (21:49:55),
  `"ended":1796584864819324` (22:21:04), command
  `lagrange-prepush --admitted --keep-going lagrange main 93e4b96c... --nightly`.
- Its `.log`: `heavy run: hung, quiet for 1806 s; stopping it` and
  `heavy run: hung: printed nothing and used no CPU for 30 minutes, exit 124`,
  nothing else: the admitted wrapper printed nothing.
- `/home/gate/loops/logs/prepush-93e4b96c.*`: `.seat` (1) written at
  21:49:57, no `.run`, `.log` or `.exit`: the unit never started, so the
  prepush never ran a step.
- `/srv/git/lagrange.git/lagrange-green-failed` and `lagrange-green-full`:
  `93e4b96c023b6407a224388d428d16cab00766de<TAB>prepush 93e4b96c failed with 124`
  and `...<TAB>failed prepush 93e4b96c failed with 124`.
- `/home/gate/.config/lagrange/lane-gate-lagrange.env`:
  `LANE_GATE_MAX_S_PRECOMMIT=3600`, `LANE_GATE_MAX_S_HEAVY=14400`; no wall of
  3600 s applies to a prepush.

## Goals / Non-Goals

Goal: a proof that ends without a verdict never marks main red, and the tip
is proved again. Non-goals: proposal.md.

## Decisions

- **D1. Exit 124 is no verdict, whatever ended the run.** In this platform
  124 is the exit of a deadline or a hang stop (heavy queue, holder bound,
  lane-gate wall); a red step ends 1. Rejected: reading the ticket's
  `ended_by` from `lagrange-green` (a second source for the same fact).
- **D2. Nothing is written; exit 75.** No marker, so loops keep their base;
  no `lagrange-green-full`, so the filler and the next nightly prove the tip
  again; 75 (temporary failure) shows the service as failed with the
  reason in its journal. Rejected: a new marker file nobody reads.
- **D3. No new deadline.** The measured run had none; the hang watch is the
  ceiling that ended a run that did nothing for 30 minutes, which is right.

## Risks / Trade-offs

- [A tip that hangs each time is proved again by the filler each time] -> a
  hang costs 30 minutes of one heavy seat; `green:behind` of
  `coding-loop/FR-1648` still alerts once green is older than its bound.
- [A routed run's `--routed` end hook still writes a red `green-full`
  verdict row for 124] -> left as is; the `green:proofs` streak needs two.

## Forward review

### Related changes

- `select-tests-for-data-files-and-alarm-a-red-proof`: none needed; it alarms on a red proof, which this keeps for a real red.

### Options

Two-way door: one branch in one script.

### Load and time budget

None new; a 124 now costs one more proof of the tip on a free seat.

### Complexity

O(1).

### Resource bounds

The existing ceilings: the hang watch (30 min), the holder bound (180 min).

### Recursion and re-entry

The next `lagrange-green` run proves the same tip once; the mirror lock keeps one run at a time.

### Failure and degraded mode

A run that ends 124 leaves main's state as it was; the service shows failed with the line in its journal.

### Security and tenancy

n/a: one account's mirror files.

### Public interface

Exit 75 and the line `deadline, not a verdict` of `lagrange-green`. Compatible: no reader parses its exit.

### Observability

The journal of `lagrange-green-full.service` names the sha and the log.

### Second and third step

Read the hang watch's `ended_by` in the `--routed` verdict row so a cut-short routed proof records no red row either.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:78-95`,
`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:162-183`.
