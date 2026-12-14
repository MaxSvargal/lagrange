## ADDED Requirements

### Requirement: `coding-loop/FR-2242` - the health pass alerts on a ballooning seat directory

The units collector SHALL write, for each loop account, one line per
directory under the account's lane-gate root that holds a git clone:
`seat BYTES GARBAGE_BYTES PATH`, BYTES the directory's disk usage and
GARBAGE_BYTES the `size-garbage` of `git count-objects -v`, or
`unread PATH REASON` when either cannot be read. The health pass SHALL
raise the alert `seatdisk:PATH` for a seat whose BYTES are over the size
bound or whose GARBAGE_BYTES are over the garbage bound, naming both
figures and both bounds, and for each `unread` line (it fails closed).
The bounds SHALL be the pass's `--seat-max-gb` (default 20) and
`--seat-garbage-mb` (default 1024), which the `loop_host` role passes
from `lagrange_health_seat_max_gb` and `lagrange_health_seat_garbage_mb`.
The alert SHALL resolve once the seat is back under both bounds.

#### Scenario: a seat over either bound alerts {#coding-loop/FR-2242/S1}
- **GIVEN** collector lines for one seat of 25 GB with no garbage, one of 2 GB with 2 GB of garbage and one of 2 GB with 10 MB of garbage
- **WHEN** the health pass runs with the default bounds
- **THEN** the first two seats each have a `seatdisk:` alert naming their figures and the third has none

#### Scenario: a seat it cannot read alerts {#coding-loop/FR-2242/S2}
- **GIVEN** a collector line `unread PATH du failed`
- **WHEN** the health pass runs
- **THEN** it raises `seatdisk:PATH` naming the reason

#### Scenario: the collector measures a seat {#coding-loop/FR-2242/S3}
- **GIVEN** an account home with `lane-gate/demo`, a git clone holding a 3000-byte `tmp_pack_*` file
- **WHEN** `lagrange-health-units` runs for that account
- **THEN** `seatdisk-ACCOUNT.txt` holds a `seat` line for the clone whose garbage is at least 2 KiB and whose bytes are at least the file's
