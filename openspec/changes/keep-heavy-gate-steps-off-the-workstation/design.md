## Context

`testing/FR-1247` (approved, 13 of 14 tasks done) runs a lane's
precommit on the loop host on its exact working tree when the Mac waited
past a slot deadline or its load is above its cores. `testing/FR-1347`
(approved) routes a heavy run to the seat with the lowest expected
finish; `testing/FR-1348` admits under a load ceiling. Compile and format
are seconds and give the writer its first feedback; the test lanes,
credo, sobelow and the process checks are the minutes.

## Goals / Non-Goals

**Goals:** the Mac never runs a heavy step while a host is reachable.
**Non-Goals:** those of the proposal.

## Decisions

**D1. A per-seat list of local steps.** `heavy: [local_steps: [...]]`
names the precommit steps that stay local. Absent, behaviour is today's.
The host run receives the rest as its step list, so the two halves never
run a step twice.

**D2. Local first, then the host, one verdict.** The local steps run
first; red stops there. Green sends the tree to the host for the rest.
The verdict is written only when both halves are green, keyed by the
same tree hash, so `testing/FR-1172`-style skips still work.

**D3. Remote seats only for heavy runs.** With `local_steps` set, the
router of `testing/FR-1347` drops the local seat from its candidates.

**D4. Degraded mode is local, said once.** SSH failure (no answer, auth)
runs the rest locally after `precommit: host HOST unreachable (ERROR);
running the heavy steps here`. A host that answers but is busy is waited
for, with its queue position printed.

## Risks / Trade-offs

- [Every precommit pays an SSH round trip and a tree upload] -> seconds,
  against minutes of slot wait today.
- [The host becomes the bottleneck] -> its queue is visible in
  `mix gatehouse.heavy status`; a second check host (`run-loop-checks-on-a-check-host`) adds seats.

## Reuse record

- The host precommit path of `testing/FR-1247` and the pass import of `testing/FR-1111`: reused.
- The router of `testing/FR-1347`: one filter added.

## Forward review

### Related changes

- `spend-a-gates-wall-time-on-its-idle-cores` (depends: the host precommit path).
- `route-heavy-runs-to-the-seat-that-finishes-first` (depends: the router).
- `run-loop-checks-on-a-check-host` (more remote seats).
- `admit-every-gate-run-through-one-seat` (one seat per machine; compatible).

### Options

Two-way door: one setting; deleting it restores today's behaviour.

### Load and time budget

Mac: compile and format only. Host: the rest, as it already runs for offloaded lanes.

### Complexity

One step filter and one seat filter.

### Resource bounds

The host's seat count bounds concurrent runs.

### Recursion and re-entry

The host run is told not to offload again.

### Failure and degraded mode

D4.

### Security and tenancy

n/a: the same SSH path as `testing/FR-1247`.

### Public interface

`heavy: [local_steps:]`; the degraded line.

### Observability

The precommit table marks each step `local` or `host HOST`.

### Second and third step

Compile itself can move once the host's warm build is close enough to the lane's tree.
