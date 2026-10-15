defmodule AxonnEngineContract.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_engine_contract,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "The contract a product writes against: the pipeline DSL and the behaviours " <>
          "its seam modules implement.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: []

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:spark, "~> 2.2"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
