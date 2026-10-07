defmodule AxonnCart.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_cart,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: false,
      deps: deps(),
      description: "Products in the application's database and a cart kept across visits.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp deps do
    [
      {:igniter, "~> 0.6"},
      kit(),
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp kit do
    if File.exists?(Path.expand("../axonn_kit/mix.exs", __DIR__)),
      do: {:axonn_kit, path: "../axonn_kit", runtime: false},
      else: {:axonn_kit, "~> 0.1", runtime: false}
  end
end
