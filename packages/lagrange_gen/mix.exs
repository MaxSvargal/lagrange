defmodule LagrangeGen.MixProject do
  use Mix.Project

  @version "1.3.0"

  def project do
    [
      app: :lagrange_gen,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      consolidate_protocols: Mix.env() != :test,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Generators for an Ash and Phoenix application: entities, fields, relations, pages and operations, with tests.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        extras: ["README.md", "usage-rules.md"],
        groups_for_modules: groups()
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  # Inside the platform's repository the kit is tested against the versions the platform locks.
  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp groups do
    [
      Extension: &(&1[:tier] == :extension),
      Generators: [LagrangeGen, LagrangeGen.Plan, LagrangeGen.Build],
      "Generated code": [
        LagrangeGen.Base,
        LagrangeGen.Backend,
        LagrangeGen.Resources,
        LagrangeGen.Resources.Scoped,
        LagrangeGen.Operations,
        LagrangeGen.Operations.Scoped,
        LagrangeGen.Forms,
        LagrangeGen.Mounts,
        LagrangeGen.PageData,
        LagrangeGen.Extensions,
        LagrangeGen.Samples,
        LagrangeGen.Seeds
      ],
      "Accounts and subscriptions": ~r/^LagrangeGen\.(Accounts|Subscriptions|Entitlements)/,
      Testing: [LagrangeGen.OperationTest, LagrangeGen.ViewTest, LagrangeGen.TestHygiene]
    ]
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      gatehouse(),
      {:lagrange_app, path: "../lagrange_app"},
      {:lagrange_resource, path: "../lagrange_resource", only: :test},
      {:lagrange_test_kit, path: "../lagrange_test_kit", only: :test},
      {:gatehouse_openspec, path: "../gatehouse_openspec", only: :test},
      {:ash_postgres, "~> 2.0", only: :test},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:phoenix_live_view, "~> 1.0", only: :test},
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp gatehouse do
    if File.exists?(Path.expand("../gatehouse/mix.exs", __DIR__)),
      do: {:gatehouse, path: "../gatehouse", optional: true},
      else: {:gatehouse, "~> 0.1", optional: true}
  end
end
