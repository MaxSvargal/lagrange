defmodule Gatehouse.OpenSpec.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :gatehouse_openspec,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      consolidate_protocols: Mix.env() != :test,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      test_ignore_filters: [
        &String.starts_with?(&1, ["test/support/", "test/fixtures/"]),
        "test/shares.exs"
      ],
      description:
        "OpenSpec process checks for gatehouse: change shape, ids, status, scenario-to-test links and the mutation recorder.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files:
          ~w(.claude-plugin guides lib priv usage-rules mix.exs README.md usage-rules.md CHANGELOG.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "guides/orchestrator.md", "usage-rules.md", "CHANGELOG.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:igniter, "~> 0.6", optional: true, runtime: false},
      {:gatehouse, path: "../gatehouse"},
      {:yaml_elixir, "~> 2.11"},
      {:ash, "~> 3.0", only: :test},
      {:ash_state_machine, "~> 0.2.13", only: :test},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:stream_data, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
