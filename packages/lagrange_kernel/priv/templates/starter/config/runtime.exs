import Config

for {app, opts} <- Lagrange.Product.Runtime.config(MyApp.Product, config_env()),
    do: config(app, opts)

if config_env() != :test and System.get_env("ANTHROPIC_API_KEY") do
  config :lagrange_engine, Lagrange.Engine,
    harness: Lagrange.ModelAccess.EngineHarness,
    models: Lagrange.ModelAccess.EngineModels
end
