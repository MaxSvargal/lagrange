## 1. The pilot package

- [x] 1.1 Write `testing/FR-1636/S1` and `S2` first in `ops/test/platform/platform_laws_billing_test.exs`, running `lagrange_billing`'s suite in a child `mix test` (S2 with one resource's policy removed in a copied tree); both red today. Then make `LagrangeTestKit.start_platform/1` mount the derived suites after `start/1` as `start/0` does (SCR-001), reduce `packages/lagrange_billing/test/test_helper.exs` to one `start_platform/1` call holding only the options that need code with the rest in `packages/lagrange_billing/config/test.exs`, and add the inventory gate call to the package's precommit step. Record the package's full-run seconds on the CI host before and after in this task line (design D3). {tokens: 40000} MEASURED 2026-12-01 local: `lagrange_billing` full run 5.8 s wall (131 tests) before, 5.6 to 9.4 s wall (142 tests) after; CI-host seconds are the orchestrator's (`docs/agents/measurements.md`).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex -- the `{suite, domain}` hand-module skip replaced by `true`, so the mount adds a second copy of the held domain suite: S1 fails on the Mounted Domain module present in the output
  Caught-by: ops/test/platform/platform_laws_billing_test.exs (S1; S2 pins that a removed policy fails an example naming the resource)
  Fault-injection plan: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- the mount ignores the hand module of `testing/FR-1621`: S1 fails with each billing subject key reported twice
  Oracle: a helper that mounts only the first domain passes S1 for billing's one domain and fails S3's second domain.
  Verify: `lagrange-lane-gate lagrange step:affected --commit=TIP --wait` on 178 green.

## 2. The other six packages

- [x] 2.1 Write `testing/FR-1636/S3` first in `ops/test/platform/platform_laws_new_domain_test.exs` over a fixture package under `ops/test/support`; red today. Then move the test helpers of `lagrange_kernel`, `lagrange_engine`, `lagrange_hosting`, `lagrange_observability`, `lagrange_storage` and `lagrange_model_access` to one `start_platform/1` call with their data options in `config/test.exs` the same way (SCR-001), one commit per package, each with its before and after full-run seconds on the CI host. A domain whose derived examples fail on correct behaviour is dropped with a `reason:` naming a new draft against the kit (design Risks). {after: 1.1} {tier: mechanical} {tokens: 60000} MEASURED 2026-12-01 local: kernel 59.2 s to 59.0 s, engine 45.5 s to 45.9 s, observability 0.9 s to 1.4 s, storage 6.5 s to 6.6 s test time; hosting and model_access not run locally (`elixir_make` missing), moved mechanically; CI-host seconds are the orchestrator's (`docs/agents/measurements.md`). Dropped with a reason and the draft `make-the-derived-suites-pass-the-domains-the-platform-drops`: kernel (six domains), engine, storage.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex -- the mount reads only the first entry of `ash_domains` (`Enum.take(1)`): S3 fails with no example of the second domain; restored by an edit
  Caught-by: ops/test/platform/platform_laws_new_domain_test.exs (S3)
  Fault-injection plan: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- the mount reads only the first entry of `ash_domains`: S3 fails with no example of the second domain; `derived: false` in the fixture's `config/test.exs`: S3 fails with no example of either domain
  Oracle: a mount that reads domains at compile time of the test helper only passes S1 and fails S3 after the fixture's config gains a domain.
  Verify: `lagrange-lane-gate lagrange step:affected --commit=TIP --wait` on 178 green for each package.

## 3. The source rule

- [x] 3.1 Write `testing/FR-1637/S1` to `S4` first in `ops/test/gates/platform_laws_test.exs` over fixture package trees; red with no rule. Then add `Ops.Gates.SourceRules.PlatformLaws` in `ops/lib/gates/source_rules/platform_laws.ex` (design D2), list it in `.gatehouse.exs` `source_rules: [modules: ...]`, and name it in `packages/lagrange_test_kit/usage-rules.md`. {tokens: 30000}
  Fault-injection plan: ops/lib/gates/source_rules/platform_laws.ex -- a `reason:` is ignored: S2 fails with a failing finding; packages with no `ash_domains` are checked: S3 fails with a finding
  Oracle: a rule that only checks `derived: false` passes S1 and misses the dropped domain of S4.
  Fault-injection: `reason` forced to nil in `ops/lib/gates/source_rules/platform_laws.ex`: the S2 and domains-option reason tests failed; packages with no `ash_domains` checked: the S3 test failed; restored, 6 of 6 pass
  Caught-by: ops/test/gates/platform_laws_test.exs
  Verify: `cd ops && mix test test/gates/platform_laws_test.exs` 6 of 6 green; `mix gatehouse.step source_rules` holds

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check`, `openspec validate run-the-platform-domains-under-their-laws --strict` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000}
  Verify: `MIX_ENV=test mix compile --warnings-as-errors` exits 0; `openspec validate run-the-platform-domains-under-their-laws --strict` valid; `mix openspec.check` passed on a20c51709e (pre-push); 178 step:affected of a20c51709eec green (hotfix laws-1201h, 2026-12-01T04:09Z, slowest lane lagrange_gen 106 s)
