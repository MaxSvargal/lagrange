import Config

import_config "../../axonn_model_access/config/config.exs"
import_config "../../axonn_observability/config/config.exs"

if config_env() == :test and Mix.Project.config()[:app] == :axonn_admin_kit do
  config :axonn_admin_kit, endpoint: AxonnAdminKit.TestEndpoint
  config :phoenix, :json_library, Jason
end
