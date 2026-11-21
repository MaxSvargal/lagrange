## Context

`lagrange-lane-gate` takes a seat by `mkdir` of a lock with its pid, frees
a seat whose pid is dead, and runs the gate as a transient
`systemd --user` unit with `--pipe --wait`, in the background so a signal
reaches its trap. Its holder line is "tree T from IP since TIME".

## Goals / Non-Goals

**Goals:** no seat outlives its client by more than a minute; no unit
runs without a bound; a refusal tells how stale its holders are.

**Non-Goals:** queueing; bounding quiet children inside the gate.

## Decisions

- **D1. Watch the session, not only signals.** The script records its
  session's `sshd` pid (the nearest ancestor named `sshd`) at start, and its own parent pid; a loop beside `wait` checks every 15
  seconds that the `sshd` pid lives and that the parent pid is unchanged
  (a script whose session shell died is handed to a reaper). *Alternative:* `ClientAliveInterval`
  in sshd. Rejected: it changes every session on the host and still
  relies on the signal reaching the script.
- **D2. The limit is the unit's.** `RuntimeMaxSec` on `systemd-run`, so the
  limit holds even if the script dies with a `SIGKILL`. The script reads
  the seat's duration log (`$LANE_GATE_LOGS/durations-REPO-GATE`) and
  appends each finished run's seconds. Floor 20 minutes, factor 3 on the
  p90 of the last 20, default 90 minutes under 5 rows.
- **D3. Age in the holder file.** The holder file gains the start epoch
  and the limit; `holders` prints age and limit. A holder whose age is
  past its limit plus 60 seconds is reclaimed by `reclaim` as dead.

## Risks / Trade-offs

- [A slow but live gate is stopped at its limit] -> 3 times the p90 with a
  20-minute floor; the stop line names the limit, and a rerun takes a seat.
- [A session with no `sshd` ancestor (a local run)] -> the watch checks
  the parent pid only.

## Migration Plan

Converge the role; running seats keep the old script until they end.
Rollback: converge the previous script.

## Open Questions

None.

## Reuse record

- The script's `reclaim`, `holders` and `cleanup`.
- `systemd-run` properties (`-p RuntimeMaxSec=`).
- The seat log directory `LANE_GATE_LOGS`.

## Forward review

### Related changes

- `admit-every-gate-run-through-one-seat`: deletes the lane gate's own
  queue logic; the seat watch and the limit move with the seat if it lands
  first.
- `bound-every-gate-wait` (branch draft): bounds quiet gatehouse children.
- `spend-a-gates-wall-time-on-its-idle-cores`: owns the script's
  `deployment/FR-370`.

### Options

Two-way door: a script and three settings.

### Load and time budget

One `kill -0` and one write test every 15 seconds per seat.

### Complexity

Constant per seat.

### Resource bounds

The duration log keeps the last 100 rows per repository and gate.

### Recursion and re-entry

None.

### Failure and degraded mode

Duration log unreadable: the default limit of 90 minutes.

### Security and tenancy

The script runs as the loop account; no new privilege.

### Public interface

`lagrange-lane-gate REPO seats`; exit 124 on the limit; settings in
`lane-gate-REPO.env`.

### Observability

The seat log's `orphaned` and `limit` lines; holder age in refusals.

### Second and third step

The same session watch for the heavy-run entry.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:65-193`.
