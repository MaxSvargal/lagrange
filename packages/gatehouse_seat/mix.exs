defmodule Gatehouse.Seat.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :gatehouse_seat,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      deps: [],
      lockfile: lockfile(),
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/support"], else: ["lib"]),
      description:
        "The one seat a machine admits gate runs through, and the door that takes it before a gate compiles.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE)
      ]
    ]
  end

  def application, do: [extra_applications: []]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end
end
