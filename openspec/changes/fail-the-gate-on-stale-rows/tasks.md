## 1. Stale rows

- [ ] 1.1 `Gatehouse.Bookkeeping.stale/3` over every violation and ceiling kind. Verify: test keyed `testing/FR-303/S4`; oracle: the rewritten file's bytes.
- [ ] 1.2 `package_surface`, `graph`, `complexity` and the bytes and test ceilings call it and fail. Verify: tests keyed `testing/FR-303/S1`-`S3`; oracle: the named rows.
- [ ] 1.3 Lagrange's baselines rewritten once. Verify: `mix precommit` passes. {no-behavior: baseline rows}
