## Context

`Lagrange.Billing.Payments` (internal) chooses which `LagrangePayments` provider a billing action uses. `offered/0` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:37-58`) lists the configured providers that sell in the product's currency, and `offered_provider/1` (`:63-64`) finds one by id among them. Every caller that also needed a fallback wrote its own, next to where it was needed.

## Evidence (MEASURED 2026-11-24)

Read at `origin/main` 526adf831.

| What | Where | Count |
|---|---|---|
| Call sites of `offered_provider/1` | `billing.ex:172,504`, `changes/mark_test.ex:13`, `credit_packs.ex:72`, `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:72,78,215,409,589,668` | 10 |
| Hand-written lookups with a fallback | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:64-76,408-413,588-594,667-674`, `credit_packs.ex:71-73`, `billing.ex:501-508` | 6 |
| Distinct "not offered" answers among them | `:payments_disabled`; the release default; a listed but unconfigured provider; nil; a message string; the id itself | 6 |
| Callers of `Payments.charge/4` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:146-160`) | `git grep -nF 'Payments.charge(' -- '*.ex' '*.exs'` | 0 |
| `surface.baseline` row for it | `packages/lagrange_billing/surface.baseline:3`, `dead Lagrange.Billing.Payments.charge/4` | 1 |
| Tests that reach `renew/2`, `upgrade_amount/3` or `buy_credit_pack/4` with a provider that is not offered | `git grep -ln 'renew\|upgrade_amount\|buy_credit_pack' -- 'packages/lagrange_billing/test'` | 0 |

`packages/lagrange_billing/test/lagrange/billing/checkout_test.exs` covers `chosen_provider/1` through `checkout/4`: "a provider without configuration is not offered" (`:456`), "with no provider configured billing is off and no checkout starts" (`:466`) and "the chosen provider takes the payment and keeps the subscription" (`:443`). Nothing covers `charging_provider/1`, `provider_for/1` or the credit-pack chain.

## Target interface

```elixir
defmodule Lagrange.Billing.Payments do
  @type fallback :: :default | :listed

  @doc """
  The provider for `id`: the offered one with that id, else the first
  fallback that answers, in order. `:default` is `provider/0`, the release's
  provider. `:listed` is `LagrangePayments.Provider.fetch/1`, a listed
  provider even when it is not configured. A nil or empty id skips the
  offered lookup.
  """
  @spec resolve(String.t() | atom() | nil, [fallback()]) :: {:ok, module()} | :none
  def resolve(id, fallbacks)
end
```

Each site, today and after:

| Site | Today | After |
|---|---|---|
| `chosen_provider(nil)` | `Payments.provider()` or `:payments_disabled` | `resolve(nil, [:default])` |
| `chosen_provider(id)` | offered or `:payments_disabled` | `resolve(id, [])` |
| `paying_provider(sub, opts)` | offered `sub.provider`, else `chosen_provider(opts[:provider])` | `resolve(sub.provider, [])`, else the `chosen_provider` row above |
| `charging_provider(sub)` | offered, else `Provider.fetch`, else nil | `resolve(sub.provider, [:listed])`, `:none` read as nil |
| `provider_for(sub)` | offered, else the message | `resolve(sub.provider, [])`, `:none` read as the same message |
| `buy/4` | offered `to_string(opts[:provider])`, else `provider()`, else `:payments_disabled` | `resolve(to_string(opts[:provider]), [:default])` |
| `provider_name(id)` | offered's `name()`, else `id` | `resolve(id, [])`, `:none` read as `id` |

`provider_name/1` and `chosen_provider/1` stay as one-line private functions where they are named in more than one place. The others are inlined.

## Decisions

- **D1. Fallbacks as an ordered list, not a function per caller.** One function with an explicit list shows the six behaviours side by side, and a follow-up that aligns them edits arguments, not helpers.
- **D2. `:none`, not an error.** Each caller maps `:none` to its own answer today, so `resolve/2` takes no side.
- **D3. `to_string(nil)` stays at the credit-pack call site.** It is what `buy/4` sends today, and `""` matches no provider id. `resolve/2` treats `nil` and `""` the same, and the characterization test pins that.

## Reuse record

- `LagrangePayments.Provider.offered/1` (`lagrange@4e4560150b:packages/lagrange_payments/lib/lagrange_payments/provider.ex:153-164`) offers by currency only. Billing's `offered/0` adds the configured list, the product's declared provider and the operator's rates, so it cannot replace it.
- `LagrangePayments.Provider.fetch/1` (`lagrange@4e4560150b:packages/lagrange_payments/lib/lagrange_payments/provider.ex:120-129`) is reused as the `:listed` fallback.
- `Payments.configured/1` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:194-199`) takes a provider module from `opts[:provider]`, not an id, so it is a different question and stays.

## Other findings in this package, and where they stand

- **Order and charge maps.** `Provider` types `order`, `payment` and `charge` as `map()` with 6 keys each (`lagrange@4e4560150b:packages/lagrange_payments/lib/lagrange_payments/provider.ex:19-44`). Billing builds an order map at `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:143-151,251-261,431-446,804-816` and `credit_packs.ex:111-122`, and only one of them sets `:attempt`, which feeds the idempotency key (`Provider.key/1`). This is uncovered. It touches the payments package's public types, so it is a change of its own.
- **Stripe options.** Billing calls `LagrangePayments.Stripe.version/0` and `request_options/1` (`providers/stripe/request.ex:13,22`), a module `state-the-public-surface` sorted as internal (`sort.tsv:570`). This is uncovered.
- **`subscriptions.ex` at 1087 lines.** `fit-every-package-under-its-complexity-ceiling` task 21.2 plans a follow-up draft for it. This change shortens it by the removed helpers only.

## Risks

- A fallback order slip, for example `:default` tried before the offered id. Task 1.1 pins the order with an offered id that is not the default.
