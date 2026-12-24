## 1. The extension and the amount rule

- [ ] 1.1 Write `platform/FR-256/S1`, `S2` and `S3` first in `packages/lagrange_resource/test/lagrange/resource/amount_types_test.exs` over probe resources in `test/support`; red while no extension exists. Then add `Lagrange.Resource.AttributeRules` with the `attribute_rules` section (`money_types`, `amount_suffixes`, `allow_integer`, `allow_state`) and `Verifiers.AmountTypes`. Verify S1-S3. {tokens: 45000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/verifiers/amount_types.ex -- test the suffix with `String.contains?` instead of `String.ends_with?`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/amount_types_test.exs -- an integer named `amount_of_items` compiles

## 2. The state rule

- [ ] 2.1 Write `platform/FR-257/S1` and `platform/FR-257/S2` first in `packages/lagrange_resource/test/lagrange/resource/state_machine_only_test.exs`; red while a closed `status` list with no machine compiles. Then add `Verifiers.StateMachineOnly`, finding the machine by extension module name so the package gains no runtime dependency. Verify S1, S2 and `state_guard_test.exs`. {tokens: 35000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/verifiers/state_machine_only.ex -- treat any `status` attribute as state, with or without `one_of`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/state_machine_only_test.exs -- a free-text `status` compiles

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate verify-money-and-state-attributes --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
