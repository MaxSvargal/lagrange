## 1. Every asset directory on the lane gate (`deployment/FR-546`)

- [x] 1.1 Find the asset directories after the checkout, exclude each `node_modules` from both cleans, and prepare each in `lagrange-lane-gate`; add `--npm-only` to `lagrange-browser`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_assets_dirs_test.exs test/loop_host_lane_gate_assets_test.exs`. Oracle: S1 fails with the old single-directory clean. {tokens: 60000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_assets_dirs_test.exs test/loop_host_lane_gate_assets_test.exs`, 6 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the clean keeps only the row's assets directory
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_assets_dirs_test.exs -- "a second run keeps both node_modules and installs nothing"

## 2. The same in the prepush refresh (`deployment/FR-546`)

- [x] 2.1 Apply the directory search, the exclusions and the per-directory preparation to `lagrange-prepush --refresh`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_prepush_repos_test.exs`. Oracle: S4 fails with the old clean. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_prepush_repos_test.exs`, 6 passed (the file's setup lacked `lagrange_loop_stable_tag` and failed on the base; added).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- the old single-directory clean and preparation
  Caught-by: packages/lagrange_host/test/loop_host_prepush_repos_test.exs -- "a repository without assets installs every tracked lock's directory and keeps its node_modules"

## 3. Gates

- [x] 3.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. {no-behavior: gate runs} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 4. Adoption

- [x] 4.1 Converge the CI host and run a product prepush through its lane gate. {no-behavior: a person step} Verify: the preflight no longer reports a missing `node_modules`. {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
