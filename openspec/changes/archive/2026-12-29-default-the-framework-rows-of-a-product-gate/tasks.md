## 1. The merge (`gates/FR-067`)

- [x] 1.1 Write `gates/FR-067/S1` to `S3` first in `packages/gatehouse/test/gatehouse/config_defaults_test.exs` with two fixture extension modules; red while `Gatehouse.Config` reads no `defaults/0`. Then add the optional callback and the merge of design D1, and the source line of D3. Verify S1 to S3 and `config_test.exs`. Oracle: S1 fails when the merge is `Keyword.merge/2` at the top level only. {tokens: 25000}
  Verify: run on 2026-12-29, `config_defaults_test.exs` 5 passed and `config_test.exs` 7 passed.
  Fault-injection: packages/gatehouse/lib/gatehouse/config.ex:525 -- top-level `Keyword.merge/2` in place of the deep merge
  Caught-by: packages/gatehouse/test/gatehouse/config_defaults_test.exs:29 -- gates/FR-067/S1 (owner row loses `module:` and `file:`); "the source of a defaulted value is explained" failed too, 3 of 5 passed

## 2. The rows

- [x] 2.1 After 1.1, write `gates/FR-067/S4` first in `packages/lagrange_gen/test/lagrange_gen/gate_defaults_test.exs` over a fixture product; then add `LagrangeGen.GateDefaults` (design D2) and its line in `mix lagrange_gen.install`'s `extensions:`. Verify S4 and the installer tests. Oracle: S4 fails when the path is built from `deps/lagrange` instead of `Mix.Project.deps_paths/0`. {tokens: 20000}
  Verify: run on 2026-12-29, `gate_defaults_test.exs` 2 passed and `lagrange_gen_install_test.exs` 11 passed.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/gate_defaults.ex:18 -- owner and http paths built from `deps/lagrange` in place of `Mix.Project.deps_paths/0`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/gate_defaults_test.exs -- gates/FR-067/S4 (expects `../framework-clone/...`), 1 of 2 passed

## 3. Products (after the pin moves past 2.1)

- [x] 3.1 Reelsberry: add `LagrangeGen.GateDefaults` to `extensions:` and delete `upstream:` at `.gatehouse.exs:52`. Verify `mix precommit` exits 0 with the same step verdicts as before. {no-behavior: product adoption graded by FR-067} {tokens: 10000} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
- [x] 3.2 Axonn: the same, deleting `.gatehouse.exs:1`, the `exclude:` at `:129-131`, the `http:`, `stages:` and `hygiene: [rows:]` rows, `owner:` down to `[key: :axonn_owner]`, and `upstream:` at `:178`. Verify `mix precommit` exits 0 with the same step verdicts, and `mix gatehouse.config source_rules.owner.module --explain` names the extension. {no-behavior: product adoption graded by FR-067} {tokens: 15000} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate default-the-framework-rows-of-a-product-gate --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
