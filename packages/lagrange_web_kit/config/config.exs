import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

config :lagrange_web_kit, endpoint: LagrangeWebKit.TestEndpoint
config :phoenix, :json_library, Jason

if config_env() in [:dev, :test], do: config(:lagrange_web_kit, :pane_markers, true)

if config_env() == :test do
  config :backpex,
    pubsub_server: LagrangeWebKit.PubSub,
    translator_function: {LagrangeWeb.Test.ScreenLayout, :translate},
    error_translator_function: {LagrangeWeb.Test.ScreenLayout, :translate}
end
