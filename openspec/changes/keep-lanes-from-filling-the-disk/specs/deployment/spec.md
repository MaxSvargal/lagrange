## ADDED Requirements

### Requirement: `deployment/FR-2301` - a seat clone takes one bounded fetch at a time and keeps no garbage

Every `git fetch` that `lagrange-lane-gate` makes into a seat clone SHALL
run through `lagrange-seat-fetch CLONE ARGS...`, installed beside it.
The helper SHALL hold an exclusive lock on the clone
(`GIT_DIR/lagrange-fetch.lock`) for the whole fetch, waiting for it at
most the fetch bound; remove, before it fetches, every
`objects/pack/tmp_pack_*`, `objects/pack/tmp_idx_*` and
`objects/tmp_obj_*` file older than the garbage bound; run the fetch
under the fetch bound; and, after a fetch that fails or is stopped at its
bound, remove the garbage files that fetch wrote before it exits with the
fetch's status, 124 at the bound. With `--no-wait` it SHALL exit 75 at
once when another fetch holds the lock. The fetch bound SHALL be
`LANE_GATE_FETCH_S` (default 600 seconds) and the garbage bound
`LANE_GATE_GARBAGE_HOURS` (default 6), both written into the entry's
settings by the `loop_host` role from its settings
`lagrange_loop_lane_gate_fetch_seconds` and `lagrange_seat_garbage_hours`.
A seat report SHALL NOT stop its fetch before that bound: it runs the
helper with `--no-wait`, so it never waits behind another fetch and
moves the clone only after a fetch that succeeded.

#### Scenario: a fetch stopped at its bound leaves nothing {#deployment/FR-2301/S1}
- **GIVEN** a seat clone and a fetch that writes a `tmp_pack_*` file and then hangs, with a fetch bound of 1 second
- **WHEN** `lagrange-seat-fetch` runs it
- **THEN** it exits 124 and the clone holds no `tmp_pack_*` file

#### Scenario: old garbage goes before the fetch, a live fetch's files stay {#deployment/FR-2301/S2}
- **GIVEN** a seat clone holding a `tmp_pack_*` file aged 7 hours and one aged 1 minute
- **WHEN** `lagrange-seat-fetch` runs a fetch that succeeds
- **THEN** the old file is gone and the young one stays

#### Scenario: two fetches of one clone never overlap {#deployment/FR-2301/S3}
- **GIVEN** two `lagrange-seat-fetch` calls on one clone started together, each fetch taking 1 second
- **WHEN** both end
- **THEN** each succeeded and the second fetch started after the first ended; a third call with `--no-wait` while one runs exits 75

#### Scenario: the entry fetches only through the helper {#deployment/FR-2301/S4}
- **GIVEN** the shipped `lagrange-lane-gate`
- **WHEN** a test reads it
- **THEN** no line runs `git fetch` into a seat clone outside `lagrange-seat-fetch`, and no `timeout 5` bounds a fetch
