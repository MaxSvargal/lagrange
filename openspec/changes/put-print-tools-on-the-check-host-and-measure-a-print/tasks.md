## 1. Row packages (`deployment/FR-1594`)

- [ ] 1.1 Write `deployment/FR-1594/S1` to `S3` first in `packages/lagrange_host/test/loop_host_row_packages_test.exs` (render style of `base_packages_test.exs`); S1 and S3 are red on the base. Then add the `packages` row key, its schema entry and a tasks file next to `browser_deps.yml`. Fault-injection plan: install per row without the union (caught by S1); render a task for rows without the key (caught by S2); fail the play on a missing package (caught by S3). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_row_packages_test.exs` green (on the check host).

## 2. The measurement gate (`deployment/FR-1595`)

- [ ] 2.1 Write `deployment/FR-1595/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_measure_test.exs`; then add the `measure:NAME` gate kind, the row's `measures:` key and the usage text. Fault-injection plan: write a verdict (caught by S1); take a seat before refusing (caught by S2). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_measure_test.exs` green (on the check host).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate put-print-tools-on-the-check-host-and-measure-a-print --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
