import Config

config :ash, default_string_length_count: :codepoints

if config_env() == :test do
  config :lagrange_kernel, repo: Lagrange.Resource.TestRepo

  config :lagrange_resource,
    effects_outbox: Lagrange.Resource.Test.Fakes.Outbox,
    operator_access: [
      operator_check: Lagrange.Resource.Test.Fakes.OperatorCheck,
      step_up_check: Lagrange.Resource.Test.Fakes.StepUpCheck,
      audit_change: Lagrange.Resource.Test.Fakes.Audit,
      house_work_validation: Lagrange.Resource.Test.Fakes.HouseWork,
      operator: Lagrange.Resource.Test.Fakes.Operator
    ]

  config :lagrange_resource, Lagrange.Verification.Runtime,
    recorder: Lagrange.Resource.Test.Fakes.Recorder

  config :lagrange_resource, Lagrange.Resource.TestRepo,
    url:
      System.get_env("DATABASE_URL") ||
        "ecto://#{System.get_env("LAGRANGE_DB_SUPERUSER") || System.get_env("AXONN_DB_SUPERUSER", "postgres")}:" <>
          "#{System.get_env("LAGRANGE_DB_SUPERPASS") || System.get_env("AXONN_DB_SUPERPASS", "postgres")}@" <>
          "#{System.get_env("LAGRANGE_TEST_DB_HOST") || System.get_env("AXONN_TEST_DB_HOST") || System.get_env("LAGRANGE_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost")}:" <>
          "#{System.get_env("LAGRANGE_TEST_DB_PORT") || System.get_env("AXONN_TEST_DB_PORT") || System.get_env("LAGRANGE_DB_PORT") || System.get_env("AXONN_DB_PORT", "5432")}/" <>
          "lagrange_resource_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 10,
    log: false

  config :logger, level: :warning
end
