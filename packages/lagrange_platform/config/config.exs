import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

config :lagrange_platform,
  ash_domains: [
    Lagrange.Accounts,
    Lagrange.Tenancy,
    Lagrange.Metering,
    Lagrange.Assets,
    Lagrange.Operators,
    Lagrange.Billing,
    Lagrange.Verification,
    Lagrange.Outbox,
    Lagrange.Webhooks
  ]

if config_env() == :test do
  config :lagrange_platform, Lagrange.Tenancy.Lifecycle,
    participants: [
      Lagrange.Billing.TenantLifecycle,
      Lagrange.Accounts.TenantLifecycle,
      Lagrange.Metering.TenantLifecycle,
      Lagrange.Storage.TenantLifecycle
    ]
end
