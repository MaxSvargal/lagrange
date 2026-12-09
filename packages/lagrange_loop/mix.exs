defmodule LagrangeLoop.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_loop,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      test_ignore_filters: [&String.starts_with?(&1, ["test/support/", "test/fixtures/"])],
      description:
        "Runs a product's OpenSpec change through a coding loop: a worktree per change, a run per task, the agent CLI as coder and the product's gate as grader.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse"},
      {:gatehouse_openspec, path: "../../packages/gatehouse_openspec"},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:lagrange_models, path: "../lagrange_models"},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:yaml_elixir, "~> 2.11"},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:boundary, "~> 0.10", runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end
end
