import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "billing.exs"

if config_env() == :test do
  config :lagrange_platform, Lagrange.Tenancy.Lifecycle,
    participants: [
      Lagrange.Billing.TenantLifecycle,
      Lagrange.Accounts.TenantLifecycle,
      Lagrange.Metering.TenantLifecycle
    ]
end
