## 1. Every asset directory on the lane gate (`deployment/FR-546`)

- [x] 1.1 Find the asset directories after the checkout, exclude each `node_modules` from both cleans, and prepare each in `lagrange-lane-gate`; add `--npm-only` to `lagrange-browser`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_assets_dirs_test.exs test/loop_host_lane_gate_assets_test.exs`. Oracle: S1 fails with the old single-directory clean. {tokens: 60000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_assets_dirs_test.exs test/loop_host_lane_gate_assets_test.exs`, 6 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the clean keeps only the row's assets directory
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_assets_dirs_test.exs -- "a second run keeps both node_modules and installs nothing"

## 2. The same in the prepush refresh (`deployment/FR-546`)

- [ ] 2.1 Apply the directory search, the exclusions and the per-directory preparation to `lagrange-prepush --refresh`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_prepush_assets_dirs_test.exs`. Oracle: S4 fails with the old clean. {tokens: 40000}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. {no-behavior: gate runs} {tokens: 10000}

## 4. Adoption

- [ ] 4.1 Converge the CI host and run a product prepush through its lane gate. {no-behavior: a person step} Verify: the preflight no longer reports a missing `node_modules`. {tokens: 5000}
