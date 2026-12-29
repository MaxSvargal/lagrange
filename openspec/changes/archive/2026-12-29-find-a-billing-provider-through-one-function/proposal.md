## Why

Billing finds the payments provider for an id in six hand-written ways, and their fallbacks differ without saying so. All six start from `Lagrange.Billing.Payments.offered_provider/1` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:63-64`) and then go their own way:

| Helper | Where | When the id is not offered |
|---|---|---|
| `chosen_provider/1` | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:64-76` | nil id: the release default (`Payments.provider/0`); an id: `{:error, :payments_disabled}` |
| `paying_provider/2` | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:408-413` | the subscription's provider, else `chosen_provider(opts[:provider])` |
| `charging_provider/1` | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:582-588` | `LagrangePayments.Provider.fetch/1`, a listed provider even when not configured, else nil |
| `provider_for/1` | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:659-666` | `{:error, "the saved payment method is at ..., which is not set up"}` |
| inline in `buy/4` | `credit_packs.ex:71-73` | the release default, even when an id was given |
| `provider_name/1` | `billing.ex:501-508` | the id itself |

So a credit-pack purchase with a provider id that is no longer offered goes to the release default, while a plan checkout with the same id is refused. Nothing in the code says whether that difference is meant. `offered_provider/1` has 10 call sites. `Payments.charge/4` (`packages/lagrange_billing/lib/lagrange/billing/payments.ex:146-160`) has none: `git grep -F 'Payments.charge('` over `*.ex` and `*.exs` finds nothing, and `packages/lagrange_billing/surface.baseline:3` already lists it as `dead`. Renewals call `provider.charge` through `LagrangePayments.Renewal.step` instead (`packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:642-657`).

## What Changes

- `Lagrange.Billing.Payments.resolve/2` answers the provider for an id, with the fallbacks the caller names, as `{:ok, module}` or `:none`. Each of the six sites calls it with the fallbacks it uses today. The difference between a credit pack and a checkout becomes an argument a reader can see.
- The five private helpers and the inline chain go. Each caller keeps its own error value: `:payments_disabled`, the saved-method message or nil.
- `Payments.charge/4` and its `surface.baseline` row go.
- Characterization tests pin each path's answer for an offered id, an id that is listed but not configured, an unknown id and nil, before anything moves.

## Non-Goals

- Deciding whether a credit pack should fall back to the default where a checkout refuses. The tests pin today's answer. A change to it is a behaviour change for its own change, with the owner's answer.
- Making renewals check `Provider.recurring?/1` the way `Payments.checkout/3` does.
- The order and charge maps that `LagrangePayments.Provider` types as `map()` (`lagrange@4e4560150b:packages/lagrange_payments/lib/lagrange_payments/provider.ex:19-44`), the Stripe options billing takes from an internal payments module, and the split of `subscriptions.ex` (1087 lines). See this change's design for where each one stands.

## Impact

- `packages/lagrange_billing`: `payments.ex`, `subscriptions.ex`, `credit_packs.ex`, `billing.ex` and `surface.baseline`. The plain lookups that want no fallback (`billing.ex:172`, `changes/mark_test.ex:13`, `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:78` and `:215`) keep calling `offered_provider/1`.
- `Lagrange.Billing.Payments` is `@moduledoc tier: :internal`, and no product names it (`openspec/changes/state-the-public-surface/named.tsv`; `git -C /srv/git/resher.git grep -n 'Billing.Payments' HEAD` finds nothing). `api.snapshot` is unchanged.
