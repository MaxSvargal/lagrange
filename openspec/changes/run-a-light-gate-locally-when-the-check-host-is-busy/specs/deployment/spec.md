## ADDED Requirements

### Requirement: `deployment/FR-2022` - a light gate the check host answers busy runs at once in the loop host's warm checkout

When every seat of the check host refuses a mix command of `lagrange-mix` (`deployment/FR-1676`) with exit 75 before a seat took the run, and the command is a light gate, any command but `lagrange.loop`, `prepush` and `gatehouse.heavy`, the shim SHALL run it at once in the repository's warm checkout on its own host, `LAGRANGE_MIX_WARM/REPO`, instead of waiting for a seat. It SHALL hold the checkout's lock for the run, so one local run of a repository runs at a time and a second waits on the lock; check the sent work tree out detached there; run it through `lagrange-mix-seat` at nice 19 with `LAGRANGE_MIX_RUN=local:PID`; and put the checkout back at its HEAD afterwards. Its output, exit, changed files, index, commit and verdict rows SHALL come back as a seat's do. A run that cannot start there, with no warm checkout, a `mix.lock` of the sent tree other than the warm checkout's, or a sent tree the checkout cannot fetch, SHALL record no verdict and print one line saying why, and the command SHALL wait for a seat as `deployment/FR-1676` sets. A heavy gate SHALL wait for a seat as before. Each verdict row the shim appends to the checkout's record SHALL carry `host`, `local` for a local run and the check host for a seat's.

#### Scenario: a busy light gate runs locally and records host local {#deployment/FR-2022/S1}
- **GIVEN** a loop host whose check host answers exit 75 and a warm checkout of the repository with the work tree's `mix.lock`
- **WHEN** a gate command runs through the shim
- **THEN** it runs in the warm checkout at nice 19 with no seat and no fallback line, the file it changed comes back to the work tree, its verdict row lands in the checkout's record with `"host":"local"`, and the warm checkout is back on its branch and clean

#### Scenario: a busy heavy gate waits as before {#deployment/FR-2022/S2}
- **GIVEN** the same host and warm checkout
- **WHEN** `mix prepush` runs through the shim
- **THEN** it says it waits for the first free seat and runs on the seat, and nothing runs in the warm checkout

#### Scenario: a second local run waits on the lock {#deployment/FR-2022/S3}
- **GIVEN** another local run holds the warm checkout's lock
- **WHEN** a busy light gate goes to the warm checkout
- **THEN** it says another local run holds the checkout, waits, and runs there once the lock is free

#### Scenario: a changed mix.lock skips the local run {#deployment/FR-2022/S4}
- **GIVEN** a work tree whose `mix.lock` differs from the warm checkout's, or no warm checkout at all
- **WHEN** a busy light gate runs through the shim
- **THEN** it says why the local run cannot start, records no verdict, waits for the first free seat and runs there
