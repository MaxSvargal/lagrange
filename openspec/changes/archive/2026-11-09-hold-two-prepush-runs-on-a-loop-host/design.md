## Context

`lagrange-prepush` runs in `PREPUSH_CLONE` and finds a busy account by listing active `lagrange-prepush-*` units. Units are named by the short sha, so the unit cannot say which clone it runs in.

## Decisions

### D1. Seats are numbered clones

Seat 1 is `PREPUSH_CLONE`; seat `n` is `PREPUSH_CLONE-n`. The role computes the list from `lagrange_loop_prepush_seats` and loops the existing clone and `server` remote tasks over it, so each clone gets the setup the first has and a second converge changes nothing. `PREPUSH_SEATS` carries the count to the helper; an absent value means 1.

### D2. The seat is a file beside the log

The helper writes `prepush-<short>.seat` in `PREPUSH_LOGS` before starting the unit. A seat is busy when an active unit's seat file names it; a unit without a file counts as seat 1. The unit name stays `lagrange-prepush-<short>`, so `--wait`, `lagrange-green` and the post-receive hook are unchanged.

### D3. Cancel records 130

`--cancel` refuses a unit that is not active, runs `systemctl --user stop` and writes `prepush-<short>.exit` with 130 unless the unit wrote one first. `--wait` then returns 130 and prints the failing lines like any failure.

## Reuse record

| Candidate | Verdict |
|---|---|
| Per-seat unit template (`lagrange-prepush@.service`) | Not reused: the unit is transient and named by sha. |
| The exit file | Reused for the cancel. |

## Enforcement

`deployment/FR-259/S1`, `S2` and `deployment/FR-261/S1` run the real role and helper with stubs in `packages/lagrange_host/test/loop_host_prepush_test.exs`; `deployment/FR-256/S3` there fills every seat.

## Risks / Trade-offs

- [A unit killed outside `--cancel` leaves no exit file] -> `--wait` already reports it as ended without one.
