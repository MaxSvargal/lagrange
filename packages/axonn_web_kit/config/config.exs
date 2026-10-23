import Config

import_config "../../axonn_engine/config/config.exs"
import_config "../../axonn_platform/config/config.exs"

config :axonn_web, AxonnWeb, endpoint: AxonnWebKit.TestEndpoint
config :phoenix, :json_library, Jason

if config_env() in [:dev, :test], do: config(:axonn_web, :pane_markers, true)
