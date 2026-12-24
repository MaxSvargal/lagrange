## 1. The merge (`gates/FR-067`)

- [x] 1.1 Write `gates/FR-067/S1` to `S3` first in `packages/gatehouse/test/gatehouse/config_defaults_test.exs` with two fixture extension modules; red while `Gatehouse.Config` reads no `defaults/0`. Then add the optional callback and the merge of design D1, and the source line of D3. Verify S1 to S3 and `config_test.exs`. Oracle: S1 fails when the merge is `Keyword.merge/2` at the top level only. {tokens: 25000}
  Verify: `config_defaults_test.exs` S1 to S3 and `config_test.exs`, written, not run (no-check lane).
  Fault-injection: top-level `Keyword.merge/2` in place of the deep merge.
  Caught-by: `gates/FR-067/S1` (owner row loses `module:` and `file:`).

## 2. The rows

- [x] 2.1 After 1.1, write `gates/FR-067/S4` first in `packages/lagrange_gen/test/lagrange_gen/gate_defaults_test.exs` over a fixture product; then add `LagrangeGen.GateDefaults` (design D2) and its line in `mix lagrange_gen.install`'s `extensions:`. Verify S4 and the installer tests. Oracle: S4 fails when the path is built from `deps/lagrange` instead of `Mix.Project.deps_paths/0`. {tokens: 20000}
  Verify: `gate_defaults_test.exs` S4 and `lagrange_gen_install_test.exs`, written, not run (no-check lane).
  Fault-injection: owner and http paths built from `deps/lagrange` in place of `Mix.Project.deps_paths/0`.
  Caught-by: `gates/FR-067/S4` (expects `../framework-clone/...`).

## 3. Products (after the pin moves past 2.1)

- [ ] 3.1 Reelsberry: add `LagrangeGen.GateDefaults` to `extensions:` and delete `upstream:` at `.gatehouse.exs:52`. Verify `mix precommit` exits 0 with the same step verdicts as before. {no-behavior: product adoption graded by FR-067} {tokens: 10000} {tier: standard}
- [ ] 3.2 Axonn: the same, deleting `.gatehouse.exs:1`, the `exclude:` at `:129-131`, the `http:`, `stages:` and `hygiene: [rows:]` rows, `owner:` down to `[key: :axonn_owner]`, and `upstream:` at `:178`. Verify `mix precommit` exits 0 with the same step verdicts, and `mix gatehouse.config source_rules.owner.module --explain` names the extension. {no-behavior: product adoption graded by FR-067} {tokens: 15000} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate default-the-framework-rows-of-a-product-gate --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000} {tier: standard}
