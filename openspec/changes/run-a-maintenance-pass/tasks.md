## 1. Maintain

- [ ] 1.1 `mix lagrange.maintain`. Verify: tests keyed `testing/FR-302/S1`, `S2` on a temporary repo; oracle: the branch's commit list and the unchanged refs.
- [ ] 1.2 `--json`, the existing-branch refusal and the dirty-tree refusal. Verify: tests keyed `testing/FR-302/S3`, `S4`; oracle: the parsed JSON and the unchanged refs.
- [ ] 1.3 Report mode for `package_surface` and `registries`, and one gated deletion commit per dead function. Verify: test keyed `testing/FR-302/S5` on a temporary repo; oracle: the commit list and the summary.
- [ ] 1.4 Usage rules name the task and say the product picks the schedule. Verify: `mix precommit` passes. {no-behavior: docs}
