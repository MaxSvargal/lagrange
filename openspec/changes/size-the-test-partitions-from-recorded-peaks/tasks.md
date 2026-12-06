## 1. Record the peak of each part

- [ ] 1.1 Write `testing/FR-2046/S1` and `S2` first, then record each lane's peak by lane name and partition count in `Gatehouse.Tests.Store` beside the `:peak` tier, killed lanes included.
  Scenarios: `testing/FR-2049/S1` and `testing/FR-2049/S2`, the ids of this requirement since `route-a-mutation-run-to-a-lane-gate-seat` holds `testing/FR-2046`; both red on the base, where the store keeps one row per directory. Fault-injection plan: key the row by lane name only (caught by S1); skip the row of a killed part (caught by S2).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/part_peak_test.exs` green for `testing/FR-2049/S1` and `testing/FR-2049/S2`.

## 2. Size an unpinned count from the record

- [ ] 2.1 Write `testing/FR-2047/S1` to `S4` first, then take the larger of `:auto` and the recorded count in `Gatehouse.Tests.Lanes.full_run_partitions/2`.
  Scenarios: S1 and S2 red on the base. Fault-injection plan: drop the 80% share (caught by S2); let the record override a pinned count (caught by S4).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/full_run_partitions_test.exs` green for `testing/FR-2047/S1`, `testing/FR-2047/S2`, `testing/FR-2047/S3` and `testing/FR-2047/S4`.

## 3. Report a sizing fault

- [ ] 3.1 Write `testing/FR-2048/S1` to `S3` first, then add the near-cap warning and the two-half rerun of a green part killed at the cap.
  Scenarios: all three red on the base. Fault-injection plan: count a killed half as passed (caught by S3); rerun a killed part whole (caught by S2).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/sizing_fault_test.exs` green for `testing/FR-2048/S1`, `testing/FR-2048/S2` and `testing/FR-2048/S3`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate size-the-test-partitions-from-recorded-peaks --strict`. Verify each exits 0. {tokens: 10000}
