defmodule LagrangeStorage.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_storage,
      version: @version,
      test_ignore_filters: ["test/shares.exs"],
      elixir: "~> 1.18",
      start_permanent: false,
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      description:
        "Lagrange storage: tenant workspaces, object storage and assets, registered as an extension.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib test_kit priv mix.exs README.md usage-rules.md CHANGELOG.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "CHANGELOG.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [
          Extension: &(&1[:tier] == :extension),
          Storage: ~r/^Lagrange\.Storage(\.|$)/,
          Assets: ~r/^Lagrange\.Assets(\.|$)/
        ]
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test_kit"]
  defp elixirc_paths(_env), do: ["lib"]

  def application,
    do: [
      extra_applications: [:logger],
      env: [
        ash_domains: [Lagrange.Assets],
        lagrange_extensions: [default: [Lagrange.Storage.Extension]],
        tenant_lifecycle: [Lagrange.Storage.TenantLifecycle]
      ]
    ]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:stream_data, "~> 1.0"},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash_oban, "~> 0.10"},
      {:oban, "~> 2.19"},
      {:ecto_sql, "~> 3.13"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:req_s3, "~> 0.2"},
      {:multipart, "~> 0.4"}
    ]
  end
end
