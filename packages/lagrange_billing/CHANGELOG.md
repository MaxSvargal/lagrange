# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the `Lagrange.Billing` domain declares `boundary: []`, with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`). `Lagrange.Billing.Extension` has its checks on too, with the domain in `deps:`; its one call into the internal `Lagrange.Billing.Rates`, the boot check for the old rates key, stays in `dirty_xrefs`.
- `Lagrange.Billing.Payments.provider/1` and `offered/1` become `provider/0` and `offered/0`, reading currency and provider from the running product. A single-product release gets the same answer (`billing/FR-030`).
- `Lagrange.Billing.Payments` reads `payments` from the definition's `billing` section (`platform/FR-102`).
### Breaking

- `lagrange_billing/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `priv/billing/plans.yaml` is now `plans.sample.yaml`, neutral and never a
  default. `seed_plans/0` and `mix lagrange.billing.seed_plans` read
  `config :lagrange_billing, :plans_path`, a path or `{app, relative_path}`, and
  return an error naming that key when it is unset.

- `mix lagrange_billing.upgrade <from> <to>` moves billing's config keys
  from `:lagrange_platform` to `:lagrange_billing` (`platform/FR-075`).
- `mix igniter.install lagrange_billing` registers `Lagrange.Billing.Extension` in the product and writes its
  config keys the product does not set (`platform/FR-074`).
- Split from `lagrange_platform`. Config keys `Lagrange.Billing`,
  `Lagrange.Billing.Rates`, `Lagrange.Billing.Payments` and
  `:sales_contact_url` move to `:lagrange_billing`; the old keys are read for
  one more pin and warn at boot.

### Breaking

- `Lagrange.Billing.Extension` is declared `default:` in the package's
  `lagrange_extensions` app env; the kernel no longer names it. The billing
  domain and resources keep `otp_app: :lagrange_platform`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Billing.Conversion.enqueue/0`,
  `Lagrange.Billing.ProviderEvent.outcomes/0`,
  `Lagrange.Billing.Subscription.statuses/0`,
  `Lagrange.Billing.request_cancel/3`, `Lagrange.Billing.request_credit/4` and
  `Lagrange.Billing.request_plan_change/4`.
