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
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  # Inside the platform's repository the kit is tested against the versions the platform locks.
  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
