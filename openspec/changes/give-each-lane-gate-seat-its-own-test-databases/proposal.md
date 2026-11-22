## Why

On the check host 178, every lane-gate seat of a repository is a full clone,
and the seat unit carries only the row's static `env`. RESHER names its test
databases from `config/test_database.exs`: a full clone gets `resher_test`
plus `MIX_TEST_PARTITION`, so the seats `resher` to `resher-8` all use the
same `resher_test1` to `resher_test8` in the one `resher-pg-test` container.
The heavy queue admits up to three holders, so two RESHER prepush runs on two
seats run their partitions against the same databases, and each partition's
`mix test` alias creates and migrates the database the other run is using.

Evidence, 2026-11-22: RESHER prepush runs 20261121T231218Z-1576600, 20261122T041910Z-200151 and 20261122T064840Z-1629289 (seat
resher) failed in most test lanes (six of eight in 1629289) with 180 s timeouts in Postgrex
`recv`, `query_canceled` and `(stop) killed`, on a branch that changes only
OpenSpec files. During 1629289 (07:09Z to 10:07Z), heavy runs of the seats
resher-4, resher-5 and resher-6 ran at the same time. Every RESHER landing
is blocked while two RESHER seats hold at once.

RESHER already has the knob: `RESHER_TEST_PARTITION_BASE` (RESHER change 151,
task 7.4) is put in front of each lane's partition. Nothing on the platform
sets it per seat. The run ids and the overlap are under `## Evidence` in design.md.

## What Changes

- A lane-gate row MAY name `seat_env`, a list of variable names. For each
  name, `lagrange-lane-gate REPO` sets the variable to `_s<N>` in the seat
  unit of seat N, so the heavy run it enqueues carries it too (the heavy
  ticket records the enqueuer's environment).
- The seat unit always carries `LANE_GATE_SEAT=<N>`.
- The RESHER row on the check host names
  `seat_env: [RESHER_TEST_PARTITION_BASE]`, so seat 3 uses `resher_test_s3_1`
  to `resher_test_s3_8`.

## Impact

- `packages/lagrange_host`: `lagrange-lane-gate`, `lane-gate.env.j2`, the
  check host inventory row, one new test.
- No product code changes. RESHER gets up to 64 test databases in its
  container instead of 8; the container's `max_connections` (200) against
  three holders of 8 partitions with a pool of 8 (192) is read back in task
  3.2.
