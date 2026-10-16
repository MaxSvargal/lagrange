defmodule AxonnKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_kit,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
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
      Generators: [AxonnKit, AxonnKit.Plan, AxonnKit.Naming, AxonnKit.Build, AxonnKit.Wiring],
      "Generated code": [
        AxonnKit.Base,
        AxonnKit.Backend,
        AxonnKit.Resources,
        AxonnKit.Resources.Scoped,
        AxonnKit.Operations,
        AxonnKit.Operations.Scoped,
        AxonnKit.Forms,
        AxonnKit.Mounts,
        AxonnKit.PageData,
        AxonnKit.Extensions,
        AxonnKit.Extensions.Migration,
        AxonnKit.Samples,
        AxonnKit.Seeds
      ],
      "Accounts and subscriptions": ~r/^AxonnKit\.(Accounts|Subscriptions|Entitlements)/,
      Testing: [AxonnKit.OperationTest, AxonnKit.ViewTest, AxonnKit.Probe, AxonnKit.Probe.Form]
    ]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
