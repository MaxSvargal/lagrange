import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

if config_env() == :test do
  config :lagrange_kernel, Lagrange.Tenancy.Lifecycle,
    participants: [
      Lagrange.Billing.TenantLifecycle,
      Lagrange.Accounts.TenantLifecycle,
      Lagrange.Metering.TenantLifecycle,
      Lagrange.Storage.TenantLifecycle
    ]
end
