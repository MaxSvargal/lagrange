import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_platform/config/config.exs"

config :axonn_web, LagrangeWeb, endpoint: LagrangeWebKit.TestEndpoint
config :phoenix, :json_library, Jason

if config_env() in [:dev, :test], do: config(:axonn_web, :pane_markers, true)
