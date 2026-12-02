defmodule LagrangeAdminKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_admin_kit,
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
        "The operator console: sign-in, tenant, run, agent and billing pages, and the declaration a product adds pages with.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md" | Path.wildcard("documentation/dsls/*.md")],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def application do
    [
      extra_applications: [:logger],
      env: [lagrange_extensions: [default: [LagrangeAdminWeb.Extension]]]
    ]
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp aliases do
    [
      test: "test --no-start",
      cheat_sheets: ["spark.cheat_sheets --extensions LagrangeAdminWeb.ProductAdmin.Dsl"]
    ]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", optional: true, runtime: false},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_model_access, path: "../lagrange_model_access", env: Mix.env()},
      {:lagrange_observability, path: "../lagrange_observability", env: Mix.env()},
      {:lagrange_web_kit, path: "../lagrange_web_kit", env: Mix.env()},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_dashboard, "~> 0.9"},
      {:ash_phoenix, "~> 2.0"},
      {:ash_authentication_phoenix, "~> 2.0"},
      {:assent, "~> 0.3.2", override: true},
      # A pre-1.0 package pins `~> <major>.<minor>`. 0.20, not 0.21: ash_backpex 0.2 requires it.
      {:backpex, "~> 0.20.0"},
      {:ash_backpex, "~> 0.2.0"},
      # The enrollment page's QR code, rendered server-side as SVG.
      {:eqrcode, "~> 0.2"},
      {:jason, "~> 1.2"},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lazy_html, ">= 0.1.0", only: :test}
    ]
  end
end
