## 1. Internal names

- [ ] 1.1 Rename span and attribute names to `lagrange.*`, including the egress allowlist; `service.name` from the product. Verify: tests keyed `observability/FR-011/S1`, `S2`; oracle: exported span names.
- [ ] 1.2 Test kit and tooling read `LAGRANGE_X || AXONN_X`; `mix_build/3` sets both; lock `lagrange_test_roles` (taken with `axonn_test_roles` for one pin), prefix `lagrange_tpl_`. Verify: tests keyed `testing/FR-292/S1`, `S2`, `S3`.
- [ ] 1.3 Starter template and `lagrange.db.roles` docs name the derived role. Verify: generated starter's `test.exs` names no `axonn_app`.

## 2. Host

- [ ] 2.1 Add `lagrange_product` and derive every per-product default from it. Verify: molecule test keyed `deployment/FR-093/S1`; oracle: rendered unit, env file and role names equal today's for `axonn`.
- [ ] 2.2 Host-wide roles take `lagrange-*` names, disable the old units and link the old script names (`axonn-as`, `axonn-status`) for one pin. Verify: molecule test keyed `deployment/FR-093/S3`; oracle: enabled units and a second converge's `changed=0`.
- [ ] 2.4 `host.rollback`, `host.status` and `deploy-lock.sh` derive their paths from `release:`. Verify: `git grep -nE "/opt/axonn|axonn-status|axonn-as" -- packages/lagrange_host/lib packages/lagrange_host/priv/bin` is empty; rollback test with `release: "reelsberry"` names `/opt/reelsberry`.
- [ ] 2.3 Per-product node names. Verify: molecule test keyed `deployment/FR-093/S2`.

## 3. Guard

- [ ] 3.1 Report new `AXONN_` or `axonn` names in package code outside the generated-app list. Verify: gatehouse test with a fixture file is reported.
- [ ] 3.2 CHANGELOG `### Breaking` for span names. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
