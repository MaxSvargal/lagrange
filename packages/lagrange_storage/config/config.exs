import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "storage.exs"

if config_env() == :test do
  config :lagrange_platform, Lagrange.Tenancy.Lifecycle,
    participants: [
      Lagrange.Accounts.TenantLifecycle,
      Lagrange.Metering.TenantLifecycle,
      Lagrange.Storage.TenantLifecycle
    ]
end
