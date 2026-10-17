defmodule AxonnAi.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_ai,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "A chat and an assistant for an Axonn application, answering through the " <>
          "platform's AI gateway on the owner's credits.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md", "usage-rules.md"]]
    ]
  end

  def application, do: [mod: {AxonnAi.Application, []}, extra_applications: [:logger]]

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
