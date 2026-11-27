## 0. Tests first

- [x] 0.1 Write `test/gatehouse/tests/rerun_one_boot_test.exs` (app `gatehouse`) with one test per scenario of the specs, each failing before the change and passing after.
  Verified: 2026-11-26, rerun_one_boot_test.exs holds one test per scenario of both changes; 4 of 5 were red on the base.

## 1. One boot per partition

- [x] 1.1 The rerun phase runs a partition's failed tests in one `mix test --repeat-until-failure 3` boot (`testing/FR-1471`).
  Verified: 2026-11-26, FR-1471/S1 and S2 pass: one boot a lane, at most three for a lane with a red round.
- [x] 1.2 Partitions rerun in parallel within the host budget (`testing/FR-1472`).
  Verified: 2026-11-26, FR-1472/S1 and S2 pass: side by side with keep going, in failure order under the stop rule.

## 2. Verdicts

- [x] 2.1 A test that fails in any repeat stays red; the flake ledger entry is unchanged (`testing/FR-1473`).
  Verified: 2026-11-26, FR-1473/S1 passes: the failing test is red, the other reports passes alone.
- [ ] 2.2 Replay the RESHER prepush on tree b4b61e37: the rerun phase takes at most 15% of the lane phase and at most 3 boots per partition, and verdicts equal the per-test reruns on 10 replayed runs (`testing/FR-1471`).

Task 2.2 stays open: it needs the RESHER tree b4b61e37 on the check host, which this lane may not touch. The blocked note below is settled by `bound-the-one-boot-reruns-by-the-stop-rule`.

## Blocked, 2026-11-25

Stopped before 0.1; no code written. The approved text contradicts the code and other approved text:

- `testing/FR-1472` against `testing/FR-1302` (approved in `bound-the-prepush-plan-and-stop-it-at-the-first-red`, built in `run_lanes/3`). Under the stop rule FR-1302/S1 requires that only the first failed lane's test is rerun and the second lane's failures are named `not rerun`; `red_stop_test.exs` asserts it with two slots. FR-1472 requires both reruns at the same time and names no exception. Options: (a) parallel only with `GATEHOUSE_KEEP_GOING=1`, serial under the stop rule; (b) parallel always, with an SCR that gives up FR-1302/S1. Recommended: (a), stated in FR-1472; it keeps the proposal's non-goal "which failures qualify for a rerun".
- `--repeat-until-failure 3` (design, task 1.1) runs four rounds, not three (MEASURED 2026-11-25, Elixir 1.20.4: one passing test ran 4 times). FR-1471 and FR-1006/S2 say three; the flag value is the rerun count less one.
- The flag ends the whole boot at the first round with a failure (MEASURED 2026-11-25: with one failing test beside it, a passing test ran once), so one boot cannot give "each three times" and FR-1473/S1's flake verdict together. Recommended: a further boot repeats the tests that have not failed for the rounds left. Each boot takes at least one round, so three boots a partition is the most, the bound task 2.2 already names; FR-1471 should say so.
- Not resolved by the text: `--only location:` excludes every test without a listed location, so a module whose `setup_all` failed needs a boot of its own beside the located tests; a boot that crashes names no failed test and needs the per-test rerun; `red_stop_test.exs` (FR-1302/S3) counts one boot a failed test.
- 2.2 also needs the RESHER tree on the check host, which this lane may not touch.
