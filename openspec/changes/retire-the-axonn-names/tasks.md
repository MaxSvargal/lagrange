## 1. Host variables

- [ ] 1.1 Rename every `axonn_*` host role variable and register to `lagrange_*` in the `lagrange_host`, `lagrange_hosting` and `lagrange_browser` Ansible trees, their molecule scenarios, the host scripts' `-e` flags and the host tests; `axonn_slot_table` becomes `lagrange_default_slot_table`. Verify: `git grep -nE '(^|[^A-Za-z0-9_])axonn_[a-z]' -- 'packages/*/priv/ansible'` is empty; `product_names_test.exs`, `host_products_test.exs` pass.
- [ ] 1.2 The generated playbook maps old inventory names first. Verify: test keyed `deployment/FR-099/S1`.
- [ ] 1.3 Product-owned host names derive from `lagrange_product`; host-wide files take `lagrange-*` and the role removes the old. Verify: test keyed `deployment/FR-099/S2`; the `names` molecule scenario converges twice with `changed=0`.

## 2. Variables and pins

- [ ] 2.1 Host scripts and host lib read `LAGRANGE_*`, else `AXONN_*` until 2026-12-31 with one deprecation line; setters set both. Verify: test keyed `deployment/FR-099/S3`.
- [ ] 2.2 `services.env` keys become `LAGRANGE_*`; its readers take either prefix. Verify: `ops/test` starter test and the test kit's image-pin test pass.
- [ ] 2.3 The packages' test configs and tooling read `LAGRANGE_TEST_*`, `LAGRANGE_DB_SUPERUSER` and the rest first. Verify: each touched package's suite passes.

## 3. Fixtures, templates and docs

- [ ] 3.1 Test fixtures and internal identifiers take neutral names. Verify: package suites pass.
- [ ] 3.2 Generator templates and installers write no `axonn` name outside the generated-app contract. Verify: `platform/FR-065` install test.

## 4. Upgrade

- [ ] 4.1 `lagrange_kernel.upgrade` rewrites a product's `services.env`, `ops/ansible`, `ops/host/*.env`, `mix.exs` and Caddyfile names, keyed to the rename record. Verify: tests keyed `platform/FR-080/S1`, `S2`.

## 5. Gate and records

- [ ] 5.1 The `old_names` source rule with `ops/baselines/old_names.tsv`; retire the `package_surface` old-name count and ceilings. Verify: tests keyed `testing/FR-309/S1`, `S2`; `mix precommit` passes.
- [ ] 5.2 CHANGELOG `### Breaking` entries with the rename table. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
