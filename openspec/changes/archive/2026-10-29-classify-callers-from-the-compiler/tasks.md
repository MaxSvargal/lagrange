## 1. Classify

- [x] 1.1 Caller data from the compile manifests; the six classes; `callbacks:` in `.gatehouse.exs`. Verify: tests keyed `testing/FR-305/S1`, `S3`; oracle: each fixture function's class.
  - Decided 2026-10-29: lib callers come from each compiled package's beam `debug_info` (`Gatehouse.PackageSurface.Callers`), not the xref manifest: the expanded definitions already resolve `alias`, `import`, `defdelegate` and macros, and `precommit` compiles them. Test, dev and product files and an uncompiled package still use the parser; the two are unioned.
  - Decided 2026-10-29: `ops` joins `consumers:`, since the repo's gate code calls gatehouse; `callbacks: [AshAuthentication.Secret]` makes `Lagrange.Secrets.secret_for/4` a callback.
- [x] 1.2 Product classes from the canary checkout, unverified when absent. Verify: run with and without the canary; oracle: no `product` row becomes `dead`.
  - Decided 2026-10-29: `products: ["tmp/canary/*", "tmp/canary/*/apps/*"]`, the canary's clone dir. The `product` rows were seeded from one read-only run against the local axonn and Reelsberry checkouts; `mix gatehouse.surface` passed both with them and without. With no checkout a `product` row keeps its class and the step reports it unverified.
- [x] 1.3 Own-package functions must be hidden; baseline restricted to dead and test-only. Verify: test keyed `testing/FR-305/S2`; oracle: the failing row.
  - Decided 2026-10-29: `delete-the-unused-public-surface` has not landed, so today's documented own-package functions are held as `own-package` rows until it hides them; a new one fails. A package with no `surface.baseline` stays report-only, as before.

## 2. Added lines

- [x] 2.1 The gatehouse source rule on the diff. Verify: tests keyed `testing/FR-306/S1`-`S3`; oracle: the named function and hint.
  - Decided 2026-10-29: `Gatehouse.SourceRules.NewExports` (`new_exports`), registered in `Ops.Gates.SourceRules`; it judges `def` lines added since `HEAD` and untracked files, and a function `HEAD` already had (a new clause) is not judged. A mention is `Module.name` or `Last.name` in `usage-rules.md` or `usage-rules/**/*.md`.
- [x] 2.2 Lagrange's baselines rewritten; usage rules describe the rule. Verify: `mix precommit` passes. {no-behavior: baseline rows and docs}
