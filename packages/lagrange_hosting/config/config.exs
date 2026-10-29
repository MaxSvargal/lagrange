import Config

import_config "../../lagrange_model_access/config/config.exs"

config :lagrange_hosting, ash_domains: [Lagrange.Hosting, Lagrange.Hosting.Routing]

if config_env() == :test do
  config :lagrange_app, test_kit: true
end
