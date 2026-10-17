defmodule AxonnModelAccess.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_model_access,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Axonn model access: the model CLI and its driver, tiers, pins, providers, " <>
          "tenant keys and consumption, behind the engine's harness and models ports."
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:axonn_engine, path: "../axonn_engine", env: Mix.env()},
      {:axonn_platform, path: "../axonn_platform", env: Mix.env()},
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_sandbox, "~> 0.1"},
      {:ex_sandbox,
       github: "FoundryStack/ex_sandbox",
       ref: "47d67114b064b476be104b7857926603f0e41983",
       override: true},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:muontrap, "~> 2.0"},
      {:thousand_island, "~> 1.5"}
    ]
  end
end
