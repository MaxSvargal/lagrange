import Config

if config_env() == :test do
  config :lagrange_app, test_kit: true
end
