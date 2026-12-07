defmodule LagrangeBilling.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_billing,
      version: @version,
      elixir: "~> 1.18",
      test_ignore_filters: [~r{promoted/(.*/)?support/}, "test/shares.exs"],
      start_permanent: false,
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      gettext: [write_reference_line_numbers: false, sort_by_msgid: :case_sensitive],
      description:
        "Lagrange billing: plans, subscriptions, credit packs and the payment provider, registered as an extension.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md CHANGELOG.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "CHANGELOG.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [
          Extension: &(&1[:tier] == :extension),
          Billing: ~r/^Lagrange\.Billing(\.|$)/
        ]
      ]
    ]
  end

  def application,
    do: [
      extra_applications: [:logger],
      env: [
        ash_domains: [Lagrange.Billing],
        lagrange_extensions: [default: [Lagrange.Billing.Extension]],
        tenant_lifecycle: [Lagrange.Billing.TenantLifecycle]
      ]
    ]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_payments, path: "../../packages/lagrange_payments", env: Mix.env()},
      {:payment_providers, path: "../payment_providers"},
      {:boundary, "~> 0.10", runtime: false},
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash_oban, "~> 0.10"},
      {:oban, "~> 2.19"},
      {:ecto_sql, "~> 3.13"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:swoosh, "~> 1.16"},
      {:gettext, "~> 1.0"},
      {:yaml_elixir, "~> 2.11"}
    ]
  end
end
