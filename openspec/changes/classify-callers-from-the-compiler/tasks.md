## 1. Classify

- [ ] 1.1 Caller data from the compile manifests; the six classes; `callbacks:` in `.gatehouse.exs`. Verify: tests keyed `testing/FR-305/S1`, `S3`; oracle: each fixture function's class.
- [ ] 1.2 Product classes from the canary checkout, unverified when absent. Verify: run with and without the canary; oracle: no `product` row becomes `dead`.
- [ ] 1.3 Own-package functions must be hidden; baseline restricted to dead and test-only. Verify: test keyed `testing/FR-305/S2`; oracle: the failing row.

## 2. Added lines

- [ ] 2.1 The gatehouse source rule on the diff. Verify: tests keyed `testing/FR-306/S1`-`S3`; oracle: the named function and hint.
- [ ] 2.2 Lagrange's baselines rewritten; usage rules describe the rule. Verify: `mix precommit` passes. {no-behavior: baseline rows and docs}
