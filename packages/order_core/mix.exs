defmodule OrderCore.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :order_core,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: false,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Orders priced by their sources, held while the buyer pays, with promo codes, deposits, downloads and recurring plans.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md CHANGELOG.md LICENSE)
      ],
      docs: [main: "readme", source_ref: "v#{@version}", extras: ["README.md", "CHANGELOG.md"]]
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
      {:payment_providers, path: "../payment_providers"},
      {:plug_crypto, "~> 2.0"},
      {:ecto_sql, "~> 3.12", optional: true},
      {:postgrex, "~> 0.19", only: :test},
      {:stream_data, "~> 1.1", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
