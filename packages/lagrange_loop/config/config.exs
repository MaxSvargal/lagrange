import Config

config :ash, default_string_length_count: :codepoints
config :lagrange_loop, ash_domains: [Lagrange.Loop.Store]

if config_env() == :test do
  config :lagrange_loop, Lagrange.Loop.Repo,
    url:
      "ecto://#{System.get_env("LAGRANGE_DB_SUPERUSER", "postgres")}:" <>
        "#{System.get_env("LAGRANGE_DB_SUPERPASS", "postgres")}@" <>
        "#{System.get_env("LAGRANGE_TEST_DB_HOST") || System.get_env("LAGRANGE_DB_HOST", "localhost")}:" <>
        "#{System.get_env("LAGRANGE_TEST_DB_PORT") || System.get_env("LAGRANGE_DB_PORT", "5432")}/" <>
        "lagrange_loop_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    ownership_timeout: 900_000

  config :lagrange_test_kit, LagrangeTestKit,
    repos: [Lagrange.Loop.Repo],
    migrations: [Path.expand("../priv/repo/migrations", __DIR__)],
    derived: false,
    reason: "the loop store is runner state its own tests prove; non-goal of testing/FR-1636",
    sandbox: :manual,
    tiers: [:systemd]

  config :logger, level: :warning

  # A test never appends to the host's verdict stream (`coding-loop/FR-362`);
  # a test that reads one names its own through `LAGRANGE_VERDICTS`.
  config :lagrange_loop, verdicts: :off

  # A test reads no host load and asks no check seat unless it names a reader.
  config :lagrange_loop, room: :off
end
