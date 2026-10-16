defmodule AxonnPayments.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_payments,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Orders and subscription charges paid through Stripe or YooKassa: a payment " <>
          "counts only once the payment fetched from its provider confirms it.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:req, "~> 0.5"},
      {:plug, "~> 1.15"},
      {:jason, "~> 1.4"},
      {:igniter, "~> 0.6", optional: true},
      kit(),
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp kit do
    if File.exists?(Path.expand("../axonn_kit/mix.exs", __DIR__)),
      do: {:axonn_kit, path: "../axonn_kit", runtime: false, optional: true},
      else: {:axonn_kit, "~> 0.1", runtime: false, optional: true}
  end
end
