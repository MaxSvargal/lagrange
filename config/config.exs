import Config

import_config "../packages/lagrange_admin_kit/config/config.exs"

config :lagrange_engine, ash_domains: [Lagrange.Engine]
config :lagrange_resource, repo: Lagrange.Workspace.Repo

config :phoenix, :json_library, Jason
config :logger, level: :warning
