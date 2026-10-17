import Config

import_config "../../axonn_engine/config/config.exs"
import_config "../../axonn_platform/config/config.exs"

config :axonn_model_access, ash_domains: [Axonn.ModelAccess]
