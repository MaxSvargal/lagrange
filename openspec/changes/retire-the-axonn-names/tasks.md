## 1. Host variables

- [x] 1.1 Rename every `axonn_*` host role variable and register to `lagrange_*` in the `lagrange_host`, `lagrange_hosting` and `lagrange_browser` Ansible trees, their molecule scenarios, the host scripts' `-e` flags and the host tests; `axonn_slot_table` becomes `lagrange_default_slot_table`. Verify: `git grep -nE '(^|[^A-Za-z0-9_])axonn_[a-z]' -- 'packages/*/priv/ansible'` is empty; `product_names_test.exs`, `host_products_test.exs` pass.
  - Decided 2026-10-29: `lagrange_release_module` defaults to the CamelCase of `lagrange_product` plus `.Release`; a product whose release module differs sets it.
- [x] 1.2 The generated playbook maps old inventory names first. Verify: test keyed `deployment/FR-099/S1`.
  - Decided 2026-10-29: `roles/base/tasks/old_names.yml` maps every `axonn_*` hostvar whose new name is unset, in one `set_fact`, and prints one line naming them all; a new name in the inventory wins.
- [x] 1.3 Product-owned host names derive from `lagrange_product`; host-wide files take `lagrange-*` and the role removes the old. Verify: test keyed `deployment/FR-099/S2`; the `names` molecule scenario converges twice with `changed=0`.
  - Decided 2026-10-29: the deploy marker is `/run/<product>-deploy/<product>/active` found by glob; `pg-upgrade.sh`, copied alone to the host, takes the product from `LAGRANGE_PRODUCT` or the `/opt/<product>/` in its playbook path.
  - Decided 2026-10-29: `product-alert` reads `/run/<p>-deploy/active` while `release.sh` writes `/run/<p>-deploy/<product>/active`; the mismatch predates this change and is left as it is.
  - Operator: a converge on a real host under the renamed variables is unverified here; the molecule scenarios ran on local containers only.

## 2. Variables and pins

- [x] 2.1 Host scripts and host lib read `LAGRANGE_*`, else `AXONN_*` until 2026-12-31 with one deprecation line; setters set both. Verify: test keyed `deployment/FR-099/S3`.
  - Decided 2026-10-29: `priv/bin/old-names.sh` holds the one list of host script variables; every script sources it, `pg-upgrade.sh` reads its one variable inline. Setters (`accounts.env.j2`, `caddy.env.j2`, `release.sh`'s commit export) write both names for the window.
- [x] 2.2 `services.env` keys become `LAGRANGE_*`; its readers take either prefix. Verify: `ops/test` starter test and the test kit's image-pin test pass.
  - Decided 2026-10-29: `LagrangeTestKit.Env.renamed/2` prints its deprecation line once per node, held in `:persistent_term`.
- [x] 2.3 The packages' test configs and tooling read `LAGRANGE_TEST_*`, `LAGRANGE_DB_SUPERUSER` and the rest first. Verify: each touched package's suite passes.
  - Decided 2026-10-29: `AXONN_DB_HOST`/`PORT` stay the fallback after `LAGRANGE_TEST_DB_*`, as they are the generated-app contract; `AXONN_DB_SUPERUSER` is read after `LAGRANGE_DB_SUPERUSER` in the test configs only, while `platform_release_database.ex` keeps it as contract.

## 3. Fixtures, templates and docs

- [x] 3.1 Test fixtures and internal identifiers take neutral names. Verify: package suites pass.
  - Decided 2026-10-29: the `__axonn_*` example hooks, the recorder's `window.__axonn*` globals, internal module attributes and the package descriptions are renamed; the rest of the test fixtures (`Axonn.Repo` stand-ins, `axonn.test` hosts, `axonn_app` roles) are allowlisted per file in `ops/baselines/old_names.tsv` with the pattern each holds, to take neutral names when the file is next touched.
- [x] 3.2 Generator templates and installers write no `axonn` name outside the generated-app contract. Verify: `platform/FR-065` install test.
  - Decided 2026-10-29: the generator templates already name only the generated-app contract (`AXONN_DB_*`, `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`), `.axonn/plan.json` and the Hex organization; each is an allowlist row, so nothing in the templates changed.

## 4. Upgrade

- [x] 4.1 `lagrange_kernel.upgrade` rewrites a product's `services.env`, `ops/ansible`, `ops/host/*.env`, `mix.exs` and Caddyfile names, keyed to the rename record. Verify: tests keyed `platform/FR-080/S1`, `S2`.
  - Decided 2026-10-29: the step is keyed to `26055125`, the record that renamed the host variables; the host script variable list is repeated in `Lagrange.Product.Upgrade`, since the kernel cannot read `lagrange_host`'s priv. In `ops/ansible` only YAML keys and `{{ }}` expressions are rewritten, so a product value such as `apps/axonn_web` stays.

## 5. Gate and records

- [x] 5.1 The `old_names` source rule with `ops/baselines/old_names.tsv`; retire the `package_surface` old-name count and ceilings. Verify: tests keyed `testing/FR-309/S1`, `S2`; `mix precommit` passes.
  - Decided 2026-10-29: `/_axonn/serving`, the escrow keys, the `x-axonn-*` headers, cookies and `mcp__axonn__` stay frozen as cross-boundary or persisted rows; the product-facing names in 75 files (`axonn.yaml`, `axonn-slot=` markers, Caddy route ids, Stripe metadata, `bin/axonn` docs) are per-file rows, each with its pattern, to be renamed under their own window.
- [x] 5.2 CHANGELOG `### Breaking` entries with the rename table. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
