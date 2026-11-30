## 1. The skill

- [ ] 1.1 After `derive-a-products-tests-from-its-declarations` 7.1 is on main, write `testing/FR-1566/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/test_kit_skill_test.exs`, with the checks `claude_plugin_test.exs` runs through its private `skill_failures/3` (moved to a shared test helper), plus the six section markers and a new module check; S1 is red with no skill. Then write `priv/claude_plugin/skills/lagrange-test-kit/SKILL.md` (design D1). Verify the file passes and `claude_plugin_test.exs` stays green. {tokens: 30000}
  Fault-injection plan: packages/gatehouse_openspec/test/claude_plugin/test_kit_skill_test.exs -- the module check reads only the first module of the skill: S2 with `Lagrange.Examples.Nowhere` in the third section fails
  Oracle: a skill that names every section heading but routes to no usage-rules file passes the markers and fails a case asserting each section names one `usage-rules` path.

## 2. The naming rule

- [ ] 2.1 Write `testing/FR-1567/S1` to `S3` first in `ops/test/gates/kit_usage_rules_test.exs` over a fixture package, as `usage_rules_test.exs` does; all red with no rule. Then add the rule `kit_usage_rules` beside `package_usage_rules` in `ops/lib/gates/source_rules/usage_rules.ex` (design D2). Verify the file passes. The rule is red on the tree until 3.1 to 3.4; the lane commits 2.1 to 3.4 together. {tokens: 30000}
  Fault-injection plan: ops/lib/gates/source_rules/usage_rules.ex -- the rule matches the bare function name anywhere in the file: S1 fails because "check" appears in another rule line; a second run reads internal modules: S3 fails

## 3. The usage-rules gaps

- [ ] 3.1 Rewrite the surface rule of `packages/lagrange_test_kit/usage-rules.md` to name `surface/0` and the `tier: :public` modules (design D3), and name the functions of `Config`, `DataCase`, `Database`, `Events`, `Load`, `Owner`, `Shares`, `Scope` (with `use DataCase, scope:`) and `LagrangeTestKit.Laws`, grouped per module. Verify `Ops.Gates.SourceRules.findings(".", "kit_usage_rules")` names no function of the package. {after: 2.1} {no-behavior: documentation} {tokens: 15000}
- [ ] 3.2 Replace the stale `## Testing` text of `packages/lagrange_resource/usage-rules/tenant_isolation.md` with the kit as it ships (`test_kit/`, the `isolated?` exceptions), and add a "Derived suites" overview to `usage-rules/verification.md` naming `Lagrange.Resource.Test.Isolation`, `Lagrange.Resource.Test.Transitions` and `Lagrange.TestKit.Scope` with their functions, and the `hand_lines --write` wording of the task's moduledoc in the test kit rules. Verify the rule names no function of `lagrange_resource`. {after: 2.1} {no-behavior: documentation} {tokens: 15000}
- [ ] 3.3 Name the public functions of the engine kit (`Lagrange.Engine.Test`, `GeneratorRows`, `Report`, `Port.Fake`) in `packages/lagrange_engine/usage-rules.md` and of the kernel kit (`Lagrange.Platform.Test`, `Lagrange.TestKit.Context`, `Generators.Accounts`, `Generators.Tenancy`, `Lagrange.TestKit.GeneratedApp`) in `packages/lagrange_kernel/usage-rules.md`. Verify the rule names no function of either package. {after: 2.1} {no-behavior: documentation} {tokens: 15000}
- [ ] 3.4 Name the public functions of `LagrangeWeb.Journey`, `Journey.Runner`, `ScreenActions`, `Surface.Test.Gate` and `Surface.Test.Generators` in `packages/lagrange_test_kit_web/usage-rules.md`, and the hosting kit's `expire_release_retry/1`, `running_sandbox/1,2` and `slice/2` in `packages/lagrange_hosting/usage-rules.md`. Verify the rule names no function of either package, and `mix gatehouse.step source_rules` and `mix gatehouse.step rule_checks` are green on the tree (each new rule line of 3.1 to 3.4 carries the `(check: NAME)` or `(advisory: REASON)` tag `rule_checks` asks for, as `packages/lagrange_test_kit/usage-rules.md` does). {after: 2.1} {no-behavior: documentation} {tokens: 10000}

## 4. Gates

- [ ] 4.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate teach-a-product-agent-the-test-kit --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000}
