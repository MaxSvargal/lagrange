import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :lagrange_engine, ash_domains: [Lagrange.Engine]

config :lagrange_engine, Lagrange.Engine,
  resources: [
    project: Lagrange.Engine.HostProject,
    project_table: "hosting_projects",
    consumption_table: "consumption_records",
    consumption:
      if(config_env() == :prod,
        do: Lagrange.Engine.HostConsumption,
        else: Lagrange.Engine.Standalone.Consumption
      )
  ]

if config_env() == :test do
  config :lagrange_engine, Lagrange.Engine, pipelines: Lagrange.Engine.Test.Pipelines
  config :lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, ttl_ms: 0

  config :lagrange_engine, :pipelines, [Lagrange.Engine.Test.CausePipeline]
end

if config_env() == :test and
     Mix.Project.config()[:app] in [:lagrange_engine, :lagrange_test_kit_web] do
  import_config "test_with_platform.exs"
end
