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
        "The pipeline DSL and the behaviours a product implements to run on the Axonn engine.",
      package: [licenses: ["MIT"], links: %{}, files: ~w(lib mix.exs)]
    ]
  end

  def application, do: [extra_applications: [:crypto]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [{:spark, "~> 2.2"}]
  end
end
