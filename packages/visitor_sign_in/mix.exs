defmodule VisitorSignIn.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :visitor_sign_in,
      version: @version,
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Sign a web application's visitors in: mail link, Google and Telegram behind one provider behaviour.",
      package: [licenses: ["MIT"], files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE)],
      docs: [main: "readme", extras: ["README.md", "CHANGELOG.md"], source_ref: "v#{@version}"]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:plug, "~> 1.15"},
      {:plug_crypto, "~> 2.0"},
      {:jason, "~> 1.4"},
      {:ecto, "~> 3.12", optional: true},
      {:assent, "~> 0.3", optional: true},
      {:ecto_sql, "~> 3.12", only: :test},
      {:postgrex, "~> 0.19", only: :test},
      {:jose, "~> 1.11", only: :test}
    ]
  end
end
