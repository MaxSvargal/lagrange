defmodule AxonnPlatform.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_platform,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "The Axonn platform: accounts, tenancy, billing, metering, operators, " <>
          "passkeys, storage, assets, mail and webhooks."
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  defp elixirc_paths(:test), do: ["lib", "dev/standalone", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev/standalone"]
  defp elixirc_paths(_), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:axonn_payments, path: "../../sdk/axonn_payments"},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_oban, "~> 0.8"},
      {:ash_authentication, "~> 4.0"},
      {:ash_events, "~> 0.8"},
      {:bcrypt_elixir, "~> 3.0"},
      {:wax_, "~> 0.7"},
      {:nimble_totp, "~> 1.0"},
      {:oban, "~> 2.19"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:req_s3, "~> 0.2"},
      {:swoosh, "~> 1.16"},
      {:multipart, "~> 0.4"},
      {:slugify, "~> 1.3"},
      {:yaml_elixir, "~> 2.11"},
      {:telemetry, "~> 1.0"}
    ]
  end
end
