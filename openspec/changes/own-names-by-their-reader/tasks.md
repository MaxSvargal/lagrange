## 1. Internal names

- [ ] 1.1 Rename span and attribute names to `lagrange.*`, including the egress allowlist; `service.name` from the product. Verify: tests keyed `observability/FR-011/S1`, `S2`; oracle: exported span names.
- [ ] 1.2 Test kit and tooling read `LAGRANGE_X || AXONN_X`; `mix_build/3` sets both; lock `lagrange_test_roles`, prefix `lagrange_tpl_`. Verify: tests keyed `testing/FR-292/S1`, `S2`.
- [ ] 1.3 Starter template and `lagrange.db.roles` docs name the derived role. Verify: generated starter's `test.exs` names no `axonn_app`.

## 2. Host

- [ ] 2.1 Add `lagrange_product` and derive every per-product default from it. Verify: molecule test keyed `deployment/FR-093/S1`; oracle: rendered unit, env file and role names equal today's for `axonn`.
- [ ] 2.2 Host-wide roles take `lagrange-*` names and disable the old units. Verify: molecule converge leaves one alert unit enabled.
- [ ] 2.3 Per-product node names. Verify: molecule test keyed `deployment/FR-093/S2`.

## 3. Guard

- [ ] 3.1 Report new `AXONN_` or `axonn` names in package code outside the generated-app list. Verify: gatehouse test with a fixture file is reported.
- [ ] 3.2 CHANGELOG `### Breaking` for span names. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
