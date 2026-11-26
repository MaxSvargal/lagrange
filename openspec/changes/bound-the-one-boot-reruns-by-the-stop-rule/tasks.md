## 1. Rerun bounds

- [x] 1.1 Build the base change `rerun-failed-tests-in-one-boot` with these requirements in place of its `testing/FR-1471` and `testing/FR-1472`; extend `test/gatehouse/tests/rerun_one_boot_test.exs` with FR-1471/S2 and FR-1472/S2. Verify: the file and `red_stop_test.exs` pass.
  Verified: 2026-11-26, the 5 scenarios in rerun_one_boot_test.exs (4 red on the base), red_stop, lanes_alone, known_failures_rerun, host_difference, nightly_base_findings, only_tags, lanes, lanes_rerun_compile pass. red_stop's stub now names the located tests of a rerun, and FR-1302/S3 expects one boot per lane (`a b`), not one per test.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `batch_verdicts/5` never boots again for the tests a red round left
  Caught-by: packages/gatehouse/test/gatehouse/tests/rerun_one_boot_test.exs -- "a red round does not cut the other tests' runs short"
