## 1. The summary

- [ ] 1.1 Write `tree` and `lagrange` in `product-drift-summarize`. Verify `deployment/FR-289/S1` in `test/drift_summary_test.exs`. Oracle: without the keys S1 fails.
- [ ] 1.2 Compare the summary's tree with the build tree in `lagrange-status`. Verify `deployment/FR-289/S2` in `test/lagrange_status_test.exs`. Oracle: on main S2 prints `fail drift`.

## 2. The trigger

- [ ] 2.1 Add `lagrange-drift.path.j2` and install and enable it in `units.yml`. Verify `deployment/FR-290/S1` in `test/drift_units_test.exs`. Oracle: without the template S1 fails.

## 3. Gates

- [ ] 3.1 `mix precommit` and `mix openspec.check` green; a staging deploy ends `ok drift` or `warn drift` with exit 0.
