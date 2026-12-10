## Context

The proposal's lever table orders approved changes by the savings measured on 2026-12-10. This design covers only the
four gaps it specifies: `coding-loop/FR-2253`, `deployment/FR-2307`, `deployment/FR-2308` and `testing/FR-2082`.

## Decisions

- D1. A refused key is a class of ssh 255, read from its error line, not a new exit: ssh gives 255 for every
  connection failure, so the shim reads "Permission denied (publickey" and "Host key verification failed" and keeps
  every other 255 as busy, as `coding-loop/FR-1919` says today. Exit 69 (`EX_UNAVAILABLE`) tells a caller that waiting
  will not help, where 75 means "try later".
- D2. The fleet reads routing from the row's existing `checks:` key (`seats_of/2` already reads it for loop rows), so
  no new key is added; the role guard is the only thing removed.
- D3. The heavy queue keeps landing seats with the same setting as the lane gate (`lagrange_loop_lane_gate_land_seats`),
  so one knob says how many seats a landing may count on.
- D4. A deferred lane is declared by the product in its lane table, keyed on touch globs plus the closure of its test
  files, so Lagrange never decides which of a product's tests may wait for the night.

## Forward review

### Related changes

- `alert-a-check-host-that-refuses-the-loop` (`coding-loop/FR-2169`, approved, not built): its alert item is raised by
  `coding-loop/FR-2253` from the first refusal row as well as from three probes.
- `run-a-light-gate-locally-when-the-check-host-is-busy` (`deployment/FR-2022`, draft): its warm local run is also the
  path of a light gate after a refusal.
- `describe-the-host-fleet-in-one-file` (`deployment/FR-478` to `FR-481`): `deployment/FR-2307` widens who is a client.
- `run-loop-checks-on-a-check-host` (`deployment/FR-454`): the hand row stays as the escape hatch.
- `make-the-land-queue-the-one-landing-path` (`coding-loop/FR-1970`): the class `deployment/FR-2308` reads.
- `prove-main-every-night-and-name-its-reds` (`testing/FR-1496`) and `deployment/FR-423`: the nightly that runs a
  deferred lane and the base finding of its red.
- Every change of the proposal's lever table: ordered, not changed.

### Options

Two-way door: each gap. A refusal class can fall back to busy by removing its pattern; `checks:` on a check row can be removed;
`lagrange_loop_lane_gate_land_seats: 0` and `GATEHOUSE_DEFERRED=run` restore today's behaviour.

### Load and time budget

A refused route costs one ssh attempt per host, a few seconds, against the 7200 s wait it replaces. The fleet
derivation adds one filter over the rows. The heavy queue adds one count per admission. A deferred lane adds one diff
from the base and one closure lookup, which `testing/FR-1066` already computes for the run.

### Complexity

One case branch in `lagrange-mix`, one clause in the health pass, one guard removed and one refusal added in
`fleet.ex`, one admission condition in the heavy queue, one lane option in `Gatehouse.Tests.Lanes`.

### Resource bounds

Kept heavy seats are at most the seat count less one. A refused host is asked once per run.

### Recursion and re-entry

None. A refused host stays out for its run only; the next run asks it again, so an authorized key takes effect at once.

### Failure and degraded mode

A misread error line falls back to today's busy wait. A fleet row refused for a missing key stops the converge before
Ansible, as every fleet refusal does. A deferred lane whose red reaches main is found by the next nightly and is a base
finding for later branches.

### Security and tenancy

The fleet adds `restrict` lines only for rows the fleet file names with a recorded key; no key is written by hand, and
a check host authorizes no row that does not name it.

### Public interface

Exit 69 and the `build:refused:HOST CLASS` row of `lagrange-mix`; the `checks:` key on any fleet row;
`GATEHOUSE_HEAVY_LAND_SEATS`; the lane option `deferred: [touch: [glob]]` and `GATEHOUSE_DEFERRED=run`.

### Observability

The shim's refusal line and row, the `checkhost:refused:HOST` item, the heavy queue's reason "N heavy seats kept for
landings" in `heavy status`, the deferred line in the prepush log and the deferred lanes in the verdict note. The
metric `prepush_wall_seconds_p90` is read from the verdict stream (tasks 5.1 and 5.2).

### Second and third step

Once the table's rows 1-6 land, read the 5.2 rows and, where a repository is still over a third, name the step that
holds its wall and draft the next lever for it.
