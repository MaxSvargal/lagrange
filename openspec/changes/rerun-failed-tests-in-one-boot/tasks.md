## 0. Tests first

- [ ] 0.1 Write `test/gatehouse/tests/rerun_one_boot_test.exs` (app `gatehouse`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. One boot per partition

- [ ] 1.1 The rerun phase runs a partition's failed tests in one `mix test --repeat-until-failure 3` boot (`testing/FR-1471`).
- [ ] 1.2 Partitions rerun in parallel within the host budget (`testing/FR-1472`).

## 2. Verdicts

- [ ] 2.1 A test that fails in any repeat stays red; the flake ledger entry is unchanged (`testing/FR-1473`).
- [ ] 2.2 Replay the RESHER prepush on tree b4b61e37: the rerun phase takes at most 15% of the lane phase and at most 3 boots per partition, and verdicts equal the per-test reruns on 10 replayed runs (`testing/FR-1471`).
