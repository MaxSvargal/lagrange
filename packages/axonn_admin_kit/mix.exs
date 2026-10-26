defmodule AxonnAdminKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_admin_kit,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      compilers: [:boundary, :phoenix_live_view] ++ Mix.compilers(),
      description:
        "The platform's operator console: sign-in, the tenant, run, agent and billing " <>
          "pages, and the declaration a product adds its own pages with.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md" | Path.wildcard("documentation/dsls/*.md")],
        filter_modules: fn _module, meta -> meta[:tier] != :internal end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp aliases do
    [cheat_sheets: ["spark.cheat_sheets --extensions AxonnAdminWeb.ProductAdmin.Dsl"]]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", only: [:dev, :test], runtime: false},
      {:boundary, "~> 0.10", runtime: false},
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:axonn_platform, path: "../axonn_platform", env: Mix.env()},
      {:axonn_engine, path: "../axonn_engine", env: Mix.env()},
      {:axonn_model_access, path: "../axonn_model_access", env: Mix.env()},
      {:axonn_observability, path: "../axonn_observability", env: Mix.env()},
      {:axonn_web_kit, path: "../axonn_web_kit", env: Mix.env()},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_dashboard, "~> 0.9"},
      {:ash_phoenix, "~> 2.0"},
      {:ash_authentication_phoenix, "~> 2.0"},
      # A pre-1.0 package pins `~> <major>.<minor>`. 0.20, not 0.21: ash_backpex 0.2 requires it.
      {:backpex, "~> 0.20.0"},
      {:ash_backpex, "~> 0.2.0"},
      # The enrollment page's QR code, rendered server-side as SVG.
      {:eqrcode, "~> 0.2"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:axonn_test_kit, path: "../../packages/axonn_test_kit", only: :test},
      {:lazy_html, ">= 0.1.0", only: :test}
    ]
  end
end
