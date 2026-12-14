## ADDED Requirements

### Requirement: `coding-loop/FR-2633` - the units collector measures a seat at most once an hour

The units collector SHALL measure each lane-gate seat of `coding-loop/FR-2242` (its `du` and `git count-objects`) at
most once per `LAGRANGE_SEATDISK_SECONDS` (default 3600). It SHALL keep each `seat` line it measured, with the time it
measured it and the seat's path, in `DIR/.seatdisk-ACCOUNT.cache` under its run directory, written whole, and SHALL
reprint the kept line in `seatdisk-ACCOUNT.txt` while it is younger than that bound. An `unread` line SHALL NOT be kept,
so the next run measures that seat again. A seat that is gone SHALL drop out of both files. The lines of
`seatdisk-ACCOUNT.txt` SHALL keep the format of `coding-loop/FR-2242`.

#### Scenario: a second run within the hour reprints the seat line {#coding-loop/FR-2633/S1}
- **GIVEN** an account home with `lane-gate/demo`, a git clone, and a `du` on `PATH` that logs each call
- **WHEN** `lagrange-health-units` runs, the clone gains a 50000-byte file, and it runs again
- **THEN** `du` was called once, and both runs wrote the same `seat` line for the clone

#### Scenario: a kept line past the bound is measured again {#coding-loop/FR-2633/S2}
- **GIVEN** the home of S1 and `LAGRANGE_SEATDISK_SECONDS=0`
- **WHEN** `lagrange-health-units` runs, the clone gains a 50000-byte file, and it runs again
- **THEN** `du` was called twice, and the second `seat` line's bytes are at least 50000 over the first's
