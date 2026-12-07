import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

# The observability package's own suite data (`testing/FR-1636`).
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_observability,
  do: import_config("test.exs")
