## 1. The summary

- [x] 1.1 Write `tree` and `lagrange` in `product-drift-summarize`. Verify `deployment/FR-289/S1` in `test/drift_summary_test.exs`. Oracle: without the keys S1 fails.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/files/product-drift-summarize -- the `tree` and `lagrange` keys left out of the summary
  Caught-by: packages/lagrange_host/test/drift_summary_test.exs -- "the summary holds the tree's commit and its Lagrange ref"
- [x] 1.2 Compare the summary's tree with the build tree in `lagrange-status`. Verify `deployment/FR-289/S2` in `test/lagrange_status_test.exs`. Oracle: on main S2 prints `fail drift`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status -- `if summary.get("tree") and head and` became `if False and`
  Caught-by: packages/lagrange_host/test/lagrange_status_test.exs -- "a summary of an older tree is a pending check, not a failure"

## 2. The trigger

- [x] 2.1 Add `lagrange-drift.path.j2` and install and enable it in `units.yml`. Verify `deployment/FR-290/S1` in `test/drift_units_test.exs`. Oracle: without the template S1 fails.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/templates/lagrange-drift.path.j2 -- the template deleted
  Caught-by: packages/lagrange_host/test/drift_units_test.exs -- "a path unit watches the build tree's HEAD and starts the drift service"

## 3. Gates

- [x] 3.1 `mix precommit` and `mix openspec.check` green; a staging deploy ends `ok drift` or `warn drift` with exit 0. {no-behavior: moved to verify-finished-changes-on-their-hosts}
