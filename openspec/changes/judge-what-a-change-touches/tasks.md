## 1. What the check judges (`verification/FR-9200`)

- [ ] 1.1 `Gatehouse.OpenSpec.Scope`: archive frozen, diff scope, unlinked as debt, the ratchet over `openspec/check.baseline`; `mix gatehouse.openspec.check --base/--all/--baseline`; `tree_check --base/--all`; `Gatehouse.HotfixLand` passes its base. Verify `verification/FR-9200/S1` to `S5`: `mix test test/gatehouse/open_spec/scope_test.exs` in packages/gatehouse_openspec green. Landed by lane lgcheckscope-1218 ahead of approval (owner order 2026-12-18). {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scope.ex:43 -- kept archived findings whatever the diff touches
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scope_test.exs:29 -- an archived change's finding counts only when the diff touches it
- [ ] 1.2 Lagrange's `openspec/check.baseline` and the ops test that fails precommit on a registry check with no row. Verify `verification/FR-9200/S6`: `mix test test/openspec_check_baseline_test.exs` in ops green. {tier: mechanical}
  Fault-injection: openspec/check.baseline:1 -- removed the Gatehouse.OpenSpec.Validity row
  Caught-by: ops/test/openspec_check_baseline_test.exs:8 -- every registry check enters with its baseline row
- [ ] 1.3 {later: the lgsoftgates register has not landed} Per-check levels from lane lgsoftgates' register replace the `TODO(lgsoftgates)` seam in `Gatehouse.OpenSpec.Scope.live/2`. {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} `openspec validate judge-what-a-change-touches --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check` exit 0. {tier: gate}
