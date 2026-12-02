## 1. Slim the package

- [ ] 1.1 Write `billing/FR-1955/S1` and `S2` first in `packages/lagrange_payments/test/lagrange_payments/slim_test.exs`; red today. Then add the package to `packages/lagrange_payments/mix.exs` (design D3), delete the 17 moved files under `packages/lagrange_payments/lib/lagrange_payments/`, and move the config hook and fake clock offset into `packages/lagrange_test_kit/lib/lagrange_test_kit/` (design D4). Verify the file and the package suite pass. {tokens: 40000}
  Fault-injection plan: packages/lagrange_payments/mix.exs -- the package left out: S1 fails because `PaymentProviders.Provider` is not loaded
  Oracle: a slim that keeps a copy of `stripe.ex` passes S1 and fails S2's file list.

## 2. Aliases

- [ ] 2.1 Write `billing/FR-1956/S1` and `S2` first in the same file, compiling a caller with `Code.compile_string/1` and capturing the warning; red today. Then write the alias modules under `packages/lagrange_payments/lib/lagrange_payments/` (design D1, D2). Verify the file, `packages/lagrange_billing`'s suite and `packages/lagrange_hosting`'s payment tests pass. {after: 1.1} {tokens: 30000}
  Fault-injection plan: packages/lagrange_payments/lib/lagrange_payments/provider.ex -- the behaviour alias has no callbacks: S2 fails because a provider implementing it warns of no behaviour callbacks

## 3. Docs and gates

- [ ] 3.1 Update `packages/lagrange_payments/README.md` and `packages/lagrange_payments/usage-rules.md` to name the package and the window. Verify `openspec validate slim-lagrange-payments-onto-the-open-provider-package --strict` exits 0. {no-behavior: documentation} {tokens: 5000}
- [ ] 3.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000}
