import Config

if config_env() != :test and System.get_env("DATABASE_URL") do
  config :my_app, MyApp.Repo, url: System.get_env("DATABASE_URL")
end

if config_env() != :test and System.get_env("ANTHROPIC_API_KEY") do
  config :lagrange_engine, Lagrange.Engine,
    harness: Lagrange.ModelAccess.EngineHarness,
    models: Lagrange.ModelAccess.EngineModels

  config :lagrange_model_access, Lagrange.ModelAccess.Api,
    api_key: System.get_env("ANTHROPIC_API_KEY")
end

if config_env() == :prod do
  identity_from = System.get_env("IDENTITY_FROM")

  config :lagrange_kernel,
    identity_base_url: System.get_env("IDENTITY_BASE_URL"),
    identity_from: identity_from && Lagrange.Mailer.Identity.parse(identity_from)

  config :lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
    key: System.get_env("METERING_DEIDENTIFICATION_KEY")
end
