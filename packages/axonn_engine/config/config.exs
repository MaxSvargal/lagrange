import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :axonn_engine, ash_domains: [Axonn.Engine]
if config_env() in [:dev, :test] do
  config :axonn_engine, Axonn.Engine,
    resources: [
      project: Axonn.Engine.HostProject,
      project_table: "hosting_projects",
      consumption_table: "consumption_records",
      consumption: Axonn.Engine.Standalone.Consumption
    ]
end

if config_env() == :test do
  config :axonn_engine, Axonn.Engine, pipelines: Axonn.Engine.Test.Pipelines

  config :axonn, :pipelines, [Axonn.Engine.Test.CausePipeline]
end
