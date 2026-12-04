## 1. Refresh

- [x] 1.1 Write deployment/FR-1498/S1–S3 in `test/loop_host_deps_refresh_test.exs`, after `test/loop_host_green_start_test.exs`: a bare mirror, stub `mix` and helper on PATH. Then write `roles/loop_host/files/lagrange-deps-refresh` after `lagrange-green` (lock dir, verdict rows, state fallback). Oracle: without the script the test finds no outcome file. {tokens: 40000}
  Verify: `mix test test/loop_host_deps_refresh_test.exs` (in packages/lagrange_host) passes, placing the contract's scenarios (S1–S3).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deps-refresh -- the moved-lock check read every refresh as unchanged
  Caught-by: packages/lagrange_host/test/loop_host_deps_refresh_test.exs:143 -- "a green refresh moves main one commit holding the moved lock and names it landed" (and :170, :194)
- [x] 1.2 Install the script and a weekly `lagrange-deps-refresh` service and timer per prepush row in the loop_host role, schedule `lagrange_loop_deps_refresh_schedule` in `defaults/main.yml`, and assert them in the role's molecule verify. {tokens: 20000}
  Verify: `mix test test/loop_host_deps_refresh_test.exs` (in packages/lagrange_host) passes.

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
