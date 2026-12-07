import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "storage.exs"

# The storage package's own suite data (`testing/FR-1636`).
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_storage,
  do: import_config("test.exs")
