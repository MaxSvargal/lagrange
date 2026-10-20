import Config

config :ash, default_string_length_count: :codepoints

if config_env() == :test do
  config :axonn_resource,
    repo: Axonn.Resource.TestRepo,
    effects_outbox: Axonn.Resource.Test.Fakes.Outbox,
    operator_access: [
      operator_check: Axonn.Resource.Test.Fakes.OperatorCheck,
      step_up_check: Axonn.Resource.Test.Fakes.StepUpCheck,
      audit_change: Axonn.Resource.Test.Fakes.Audit,
      house_work_validation: Axonn.Resource.Test.Fakes.HouseWork,
      operator: Axonn.Resource.Test.Fakes.Operator
    ]

  config :axonn_resource, Axonn.Verification.Runtime, recorder: Axonn.Resource.Test.Fakes.Recorder

  config :axonn_resource, Axonn.Resource.TestRepo,
    url:
      System.get_env("DATABASE_URL") ||
        "ecto://#{System.get_env("AXONN_DB_SUPERUSER", "postgres")}:" <>
          "#{System.get_env("AXONN_DB_SUPERPASS", "postgres")}@" <>
          "#{System.get_env("AXONN_TEST_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost")}:" <>
          "#{System.get_env("AXONN_TEST_DB_PORT") || System.get_env("AXONN_DB_PORT", "5434")}/" <>
          "axonn_resource_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 10,
    log: false

  config :logger, level: :warning
end
