defmodule AxonnResource.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_resource,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "The Ash resource kernel: tenant isolation, state guards, operator access and the tenant scope.",
      package: [licenses: ["MIT"], links: %{}, files: ~w(lib mix.exs)]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [{:ash, "~> 3.0"}, {:ash_postgres, "~> 2.0"}]
  end
end
