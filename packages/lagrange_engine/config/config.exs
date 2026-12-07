import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

if config_env() != :prod do
  config :lagrange_engine, Lagrange.Engine,
    resources: [consumption: Lagrange.Engine.Standalone.Consumption]
end

if config_env() == :test do
  config :lagrange_engine, Lagrange.Engine, pipelines: Lagrange.Engine.Test.Pipelines
  config :lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, ttl_ms: 0

  config :lagrange_engine, :pipelines, [Lagrange.Engine.Test.CausePipeline]
end

if config_env() == :test and
     Mix.Project.config()[:app] in [:lagrange_engine, :lagrange_test_kit_web] do
  import_config "test_with_platform.exs"
end

# The engine's own suite data (`testing/FR-1636`); a package that imports this file keeps its own.
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_engine,
  do: import_config("test.exs")
