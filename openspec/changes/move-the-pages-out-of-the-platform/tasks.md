## 1. Admin console

- [ ] 1.1 Confirm the precondition. Confirm Axonn's `own-the-admin-and-record-pages` has landed and no Axonn, Reelsberry or RESHER file names `lagrange_admin_kit`, `LagrangeAdminWeb` or `LagrangeGen.RecordPages`; if not, stop and record why in this task. With design D1 confirmed, add a REMOVED delta for each other `admin-console` requirement. {no-behavior: precondition check and change documents} {tier: standard}
- [ ] 1.2 Delete the admin kit. Delete `packages/lagrange_admin_kit` and its references in `config/config.exs`, `ops/layers.exs`, `ops/lib/layers.ex`, `ops/baselines/` and `docs/agents/`, and prune `backpex` and `ash_backpex` from `mix.lock`. Verify `git grep "lagrange_admin_kit\|LagrangeAdminWeb\|LagrangeAdminKit"` finds no code and `mix precommit` exits 0. {no-behavior: deletion of a package no remaining product depends on} {tier: standard}

## 2. Record pages

- [ ] 2.1 Stop writing record pages. Write a test first in `packages/lagrange_gen/test/lagrange_gen/plan_test.exs`: a plan marking an entity `record_page` generates without error, writes no `RecordLive` file, and its output names the ignored mark. Then delete `LagrangeGen.RecordPages`, its test and its calls in `LagrangeGen.Build` and `LagrangeGen.Mounts`, the `record_page` marks `LagrangeGen.Traits` sets, record page paths in `LagrangeGen.PageController`, and the key in `priv/recipes/*.json`. Verify the package's tests. Oracle: the generated file list holds no `_record_live.ex`, and the generation exits 0.
  Fault-injection: `LagrangeGen.Plan` rejects an entity carrying `record_page`, and then the old plan fails to generate.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/plan_test.exs`.

## 3. Close

- [ ] 3.1 Update the open changes. Drop the admin kit and record pages from the open changes the proposal's Impact lists. Verify `git grep "LagrangeAdminWeb\|RecordPages"` outside the archive names only this change. {no-behavior: change documents} {tier: standard}
- [ ] 3.2 Run the gates. Run `mix precommit`, `mix openspec.check` and `openspec validate move-the-pages-out-of-the-platform --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
