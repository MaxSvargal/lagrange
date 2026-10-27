import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_platform/config/config.exs"

config :lagrange_observability, ash_domains: [Lagrange.Observability]
