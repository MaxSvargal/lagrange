## 1. Pin each lookup's answer today

- [x] 1.1 Write `packages/lagrange_billing/test/lagrange/billing/provider_lookup_characterization_test.exs` first. Use the `checkout_test.exs` setup with two configured providers (one the release default) and one listed but unconfigured provider. Assert what each path answers today for an offered id that is not the default, the unconfigured id, an unknown id and nil:
  - `Billing.checkout/4` with `provider:`;
  - `Billing.buy_credit_pack/4` with `provider:` (the unknown id goes to the default);
  - `Subscriptions.upgrade_amount/3` for a subscription saved at the unconfigured provider (priced through that listed provider);
  - `Subscriptions.renew/2` for a due subscription with a saved method at the unconfigured provider (a declined charge whose reason names the provider as not set up);
  - the provider name `Billing` shows for a subscription at an unknown id (the id itself).

  Green on `main`. Verify the new test and `cd packages/lagrange_billing && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/billing/checkout_test.exs test/lagrange/billing/payments_source_test.exs`. {tokens: 45000}
  Fault-injection plan: in `buy/4`, drop the `|| Payments.provider()` fallback; the credit-pack unknown-id case fails.
  Caught-by: `packages/lagrange_billing/test/lagrange/billing/provider_lookup_characterization_test.exs`.
  Verify: not run (operator mode). Offered `home` (default) and `other`, listed but unconfigured `yookassa` (in `LagrangePayments.Provider.all/0`, not offered), unknown `nowhere`, nil. `upgrade_amount/3` asks no provider today (it prorates the plan prices in the subscription's currency), so its test pins that the provider does not change the amount; the listed-provider pricing is pinned through `renew/2`, whose renewal charge is priced at `yookassa` (RUB, list 2000 USD) and declined naming it. The provider name is pinned through `Billing.payments/1` on paid credit purchases.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex -- the `:default` fallback dropped from the credit-pack lookup
  Caught-by: packages/lagrange_billing/test/lagrange/billing/provider_lookup_characterization_test.exs -- "an unknown id buys at the default"

## 2. One function

- [x] 2.1 Add `Lagrange.Billing.Payments.resolve/2` by the design's target interface, with a `@doc`. Replace `chosen_provider/1`, `paying_provider/2`, `charging_provider/1` and `provider_for/1` in `subscriptions.ex`, the chain in `credit_packs.ex:71-73` and the lookup in `billing.ex:501-508` by the design's site table, each keeping its own answer for `:none`. Verify the test from 1.1 unchanged, plus `checkout_test.exs`, `payments_source_test.exs`, `keep_paid_tenants_paid_test.exs` and `test/promoted/bill_tenants_for_plans_and_tokens/`. {tokens: 40000}
  Fault-injection plan: try the fallbacks before the offered lookup in `resolve/2`; the "offered id that is not the default" cases of 1.1 answer the default and fail.
  Caught-by: `packages/lagrange_billing/test/lagrange/billing/provider_lookup_characterization_test.exs`.
  Oracle: `git grep -n 'offered_provider' packages/lagrange_billing/lib` names `payments.ex` (the definition and `resolve/2`), `billing.ex:172`, `changes/mark_test.ex:13`, and `subscriptions.ex` only at `at/1` and `notification/1`.
  Verify: not run (operator mode). `resolve/2` added by the target interface. `chosen_provider/1` (one clause, `[:default]` for nil) and `paying_provider/2` stay as `with :none <- resolve(...)` one-liners, each named in two places; `charging_provider/1` and `provider_for/1` are inlined into `charged/3` and `charge/3`; `buy/4` reads a private `paying_provider/1` in `credit_packs.ex`, since `:none` must still become `{:error, :payments_disabled}` inside its `with`; `provider_name/1` calls `resolve(id, [])`. Oracle grep also names `credit_packs.ex:144` (`confirm/1`) and `effects/refund_credit_payment.ex:18`, two plain lookups with no fallback added after the design was measured; they keep `offered_provider/1`.
  Fault-injection: try the fallbacks before the offered lookup in `resolve/2`. Caught-by: the "offered id that is not the default" cases of `provider_lookup_characterization_test.exs` (not run).
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/payments.ex -- `resolve/2` tries the fallbacks before the offered lookup
  Caught-by: packages/lagrange_billing/test/lagrange/billing/provider_lookup_characterization_test.exs -- "an offered id that is not the default buys there"
- [x] 2.2 Delete `Payments.charge/4` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:146-160`) and the `dead Lagrange.Billing.Payments.charge/4` row of `packages/lagrange_billing/surface.baseline`. Verify `mix gatehouse.step package_surface`, `mix gatehouse.api` (billing's `api.snapshot` unchanged) and the package suite. {tokens: 10000} {no-behavior: a deletion of unused code}
  Fault-injection plan: keep the function but delete the baseline row; `package_surface` reports the function as unlisted dead surface. That shows the row and the function go together.
  Caught-by: `mix gatehouse.step package_surface`.
  Verify: not run (operator mode). `git grep -nF 'Payments.charge(' -- '*.ex' '*.exs'` finds no caller; the function, its row and the moduledoc's "a charge of a saved method" go. Billing's `api.snapshot` names no `Payments` function, so it is unchanged.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit find-a-billing-provider-through-one-function --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
