defmodule LagrangeTestKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_test_kit,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The test kit for an application on lagrange_app: data and conn cases, per-test config, fakes, event waits, seeds and tiers.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "usage-rules.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger, :ex_unit, :inets, :ssl],
      env: [
        gatehouse_source_rules: [
          LagrangeTestKit.SourceRules.PlatformReads,
          LagrangeTestKit.SourceRules.FormRecovery,
          LagrangeTestKit.SourceRules.SmokeFiles,
          LagrangeTestKit.SourceRules.JourneyWaits,
          LagrangeTestKit.SourceRules.WorkspaceIo,
          Gatehouse.SourceRules.Declared
        ]
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    System.get_env("MIX_DEPS_PATH") ||
      if File.dir?(Path.expand("../../deps", __DIR__)),
        do: Path.expand("../../deps", __DIR__),
        else: "deps"
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:ash, "~> 3.0"},
      {:ecto_sql, "~> 3.12"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix, "~> 1.8"},
      {:telemetry, "~> 1.2"},
      {:jason, "~> 1.4"},
      {:mox, "~> 1.2"},
      {:req, "~> 0.5", optional: true},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:ash_postgres, "~> 2.0", only: :test},
      {:oban, "~> 2.19", only: :test},
      gatehouse()
    ]
  end

  defp gatehouse do
    if File.exists?(Path.expand("../gatehouse/mix.exs", __DIR__)),
      do: {:gatehouse, path: "../gatehouse", optional: true},
      else: {:gatehouse, "~> 0.1", optional: true}
  end
end
