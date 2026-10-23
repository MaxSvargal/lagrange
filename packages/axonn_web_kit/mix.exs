defmodule AxonnWebKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_web_kit,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The web code two Axonn apps share: streamed downloads, security headers, " <>
          "endpoint origins, live session revocation and the passkey ceremony JS.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib assets/js mix.exs README.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:plug, "~> 1.15"},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_live_view, "~> 1.2"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:stream_data, "~> 1.0", only: :test}
    ]
  end
end
