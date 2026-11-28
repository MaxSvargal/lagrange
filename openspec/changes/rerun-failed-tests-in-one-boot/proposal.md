## Why

When a prepush partition has tests that failed under load, Gatehouse (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:611`) reruns each failed test alone three times, each run in its own `mix test` boot, and goes through the partitions one after another. On the RESHER prepush on the check host, 17 failed tests became 51 boots and about 6000 s of a 7234 s run, while the tests themselves take 10-100 s each. A boot costs 125-222 s.

## Evidence

All MEASURED 2026-11-21 from `~/.claude/orchestrator/research-checks-speed-1121.md`:

- Check host gate@178.172.172.255, RESHER tree b4b61e37 (`~/loops/logs/manual-prepush-train-1121d-3.log`): queue wait 6351 s, run 7234 s. Lane phase: 8 partitions plus browser and storage, partition walls 780-978 s. 17 failures, all "passes alone 3 times".
- Rerun phase: 17 tests x 3 runs, one `mix test` boot each, partitions one after another: 51 boots from 12:39 to 14:19 local, about 6000 s of the 7234 s.
- Lane start overhead per boot: storage 210 s, browser 125 s, test-8of8 222 s, test-6of8 176 s.
- Lagrange: 308 "passes alone 3 times, failed under load" lines in 46 dev1 prepush runs 2026-11-18 to 2026-11-21 (`old_names_upgrade_test` 30, `gates/runs_test` 14, `extension_upgrade_test` 13).

Estimate (not measured): about 5400 s saved per RESHER prepush, 3 a day, 270 wall minutes; Lagrange 100-230 wall minutes a day (boot cost per package not measured).

## What Changes

- For each partition, one boot runs all of its failed tests three times with `mix test --repeat-until-failure 3 file:line ...` (`testing/FR-1471`).
- The rerun partitions run in parallel within the host budget (`testing/FR-1472`).
- A test that fails alone is still red and the flake ledger entry is unchanged (`testing/FR-1473`).

## Non-Goals

- Changing which failures qualify for a rerun or how a flake is recorded.
- Reducing the lane start overhead itself (the kit database and tiers do that in the RESHER change 207).

## Impact

`packages/gatehouse` (`Gatehouse.Tests.Lanes`, rerun phase).

## Consumers

- RESHER's prepush, on a green run with failures under load: the rerun phase is at most 3 boots per partition instead of 51 boots in total (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`).
  Cost: one failing test in a batch could hide behind another in the same boot, which the per-test result of `--repeat-until-failure` already separates.
  Escape hatch: `--rerun-per-test` restores one boot per test.
- Lagrange's own prepush: the same rerun for its packages (`packages/gatehouse/lib/gatehouse/budget.ex`).
  Cost: the same.
  Escape hatch: the same.
