import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_platform/config/config.exs"

config :lagrange_web_kit, endpoint: LagrangeWebKit.TestEndpoint
config :phoenix, :json_library, Jason

if config_env() in [:dev, :test], do: config(:lagrange_web_kit, :pane_markers, true)
