## 1. Flags

- [ ] 1.1 The item shape and its text and JSON renderers; `host.status` and `host.deploy` use it. Verify: test keyed `deployment/FR-096/S2`; oracle: the decoded JSON for a stubbed failing item.
- [ ] 1.2 `--dry-run` on `converge`, `deploy`, `pg_upgrade` and `rollback`. Verify: test keyed `deployment/FR-096/S1`; oracle: the stubbed runner records no call.
- [ ] 1.3 `next` on every failing item. Verify: test keyed `deployment/FR-096/S3`; oracle: the last line of a failed deploy.
- [ ] 1.4 README, usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
