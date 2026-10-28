## 1. Brief

- [ ] 1.1 Move `Ops.ContextBrief` to `Gatehouse.Brief` with the `brief:` settings and `mix gatehouse.brief`. Verify: tests keyed `verification/FR-047/S1`, `S2`, `S3` over a fixture product; oracle: axonn's brief for `Hosting` is byte-equal before and after.
- [ ] 1.2 `--json`. Verify: test keyed `verification/FR-047/S4`; oracle: the decoded map's keys.
- [ ] 1.3 Gatehouse usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
