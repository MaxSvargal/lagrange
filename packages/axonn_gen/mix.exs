defmodule AxonnGen.MixProject do
  use Mix.Project

  @version "1.3.0"

  def project do
    [
      app: :axonn_gen,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Generators for an Ash and Phoenix application: entities, fields, relations, " <>
          "pages and operations, each with its test.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        filter_modules: fn _module, meta -> meta[:tier] != :internal end,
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
      Generators: [AxonnGen, AxonnGen.Plan, AxonnGen.Build],
      "Generated code": [
        AxonnGen.Base,
        AxonnGen.Backend,
        AxonnGen.Resources,
        AxonnGen.Resources.Scoped,
        AxonnGen.Operations,
        AxonnGen.Operations.Scoped,
        AxonnGen.Forms,
        AxonnGen.Mounts,
        AxonnGen.PageData,
        AxonnGen.Extensions,
        AxonnGen.Samples,
        AxonnGen.Seeds
      ],
      "Accounts and subscriptions": ~r/^AxonnGen\.(Accounts|Subscriptions|Entitlements)/,
      Testing: [AxonnGen.OperationTest, AxonnGen.ViewTest, AxonnGen.TestHygiene]
    ]
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      gatehouse(),
      app(),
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

  defp app do
    if File.exists?(Path.expand("../axonn_app/mix.exs", __DIR__)),
      do: {:axonn_app, path: "../axonn_app"},
      else: {:axonn_app, "~> 1.0", organization: "axonn"}
  end
end
