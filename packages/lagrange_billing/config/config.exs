import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "billing.exs"

if config_env() == :test, do: import_config("test.exs")
