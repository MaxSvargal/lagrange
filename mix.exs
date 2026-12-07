defmodule OrderCore.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :order_core,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: false,
      deps: deps(),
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

  def application, do: [extra_applications: [:logger]]

  defp deps do
    [
      {:payment_providers, path: payment_providers()},
      {:stream_data, "~> 1.1", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp payment_providers,
    do:
      System.get_env("PAYMENT_PROVIDERS_PATH") ||
        Path.expand("../payment_providers", __DIR__)
end
