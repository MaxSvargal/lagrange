defmodule LagrangeKernel.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_kernel,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [
        ~r{promoted/(.*/)?support/},
        "test/shares.exs",
        &String.starts_with?(&1, "test/fixtures/")
      ],
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      gettext: [write_reference_line_numbers: false, sort_by_msgid: :case_sensitive],
      description:
        "The Lagrange kernel: accounts, tenancy, metering, operators, passkeys, " <>
          "mail, webhooks and the product DSL.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib test_kit priv mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto, :eex],
      env:
        [
          ash_domains: [
            Lagrange.Accounts,
            Lagrange.Tenancy,
            Lagrange.Metering,
            Lagrange.Operators,
            Lagrange.Verification,
            Lagrange.Outbox,
            Lagrange.Webhooks,
            Lagrange.Integrations
          ],
          tenant_lifecycle: [Lagrange.Accounts.TenantLifecycle, Lagrange.Metering.TenantLifecycle],
          tenant_source: Lagrange.Tenancy,
          effects_outbox: Lagrange.Outbox,
          operator_access: [
            operator_check: Lagrange.Operators.Checks.ActorIsOperator,
            step_up_check: Lagrange.Operators.Checks.RecentSecondFactor,
            audit_change: Lagrange.Operators.Changes.Audit,
            house_work_validation: Lagrange.Operators.Validations.HouseWorkOnly,
            operator: Lagrange.Operators.Operator
          ]
        ] ++ examples(Mix.env())
    ]
  end

  defp examples(:test),
    do: [examples_product: Lagrange.Platform.TestSupport.ExamplesProduct]

  defp examples(_env), do: []

  defp elixirc_paths(:test), do: ["lib", "test_kit", "dev/standalone", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev/standalone"]
  defp elixirc_paths(_), do: ["lib"]

  defp docs do
    [
      main: "readme",
      filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
      extras:
        ["README.md", "usage-rules.md"] ++
          ["documentation/getting-started.md"] ++
          Path.wildcard("usage-rules/*.md") ++ Path.wildcard("documentation/dsls/*.md"),
      groups_for_extras: ["Usage rules": ~r/usage-rules/, DSLs: ~r{documentation/dsls}],
      groups_for_modules: [
        Extension: &(&1[:tier] == :extension),
        Product: ~r/^Lagrange\.Product(\.(?!Verifiers\.|Transformers\.)|$)/,
        Platform: ~r/^Lagrange\.Platform\./,
        Tenancy: ~r/^Lagrange\.Tenancy(\.|$)/,
        Accounts: ~r/^Lagrange\.Accounts(\.|$)/,
        Passkeys: ~r/^Lagrange\.Passkeys(\.|$)/,
        Operators: ~r/^Lagrange\.Operators(\.|$)/,
        Metering: ~r/^Lagrange\.Metering(\.|$)/,
        Outbox: ~r/^Lagrange\.Outbox(\.|$)/,
        Webhooks: ~r/^Lagrange\.Webhooks(\.|$)/,
        Verification: ~r/^Lagrange\.Verification(\.|$)/,
        Mail: ~r/^Lagrange\.Mailer(\.|$)/,
        HTTP: ~r/^Lagrange\.Http(\.|$)/,
        Utilities: [
          Lagrange.AdvisoryLock,
          Lagrange.ChallengeToken,
          Lagrange.Host,
          Lagrange.Json,
          Lagrange.Poll,
          Lagrange.Secrets,
          Lagrange.Slug
        ],
        "Compile-time checks": ~r/^Lagrange\.Product\.(Verifiers|Transformers)\./
      ]
    ]
  end

  defp lockfile do
    case System.get_env("LAGRANGE_TEMPLATE_LOCKFILE") do
      nil -> kernel_lockfile()
      path -> path
    end
  end

  defp kernel_lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp aliases do
    [
      test: "test --no-start",
      cheat_sheets: [
        "spark.cheat_sheets --extensions Lagrange.Passkeys.Strategy,Lagrange.Product.Dsl"
      ]
    ]
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test, optional: true},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_host, path: "../lagrange_host", runtime: false},
      {:lagrange_payments, path: "../lagrange_payments", optional: true, env: Mix.env()},
      {:payment_providers, path: "../payment_providers", optional: true},
      {:boundary, "~> 0.10", runtime: false},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:sourceror, "~> 1.7"},
      {:ash_oban, "~> 0.10"},
      {:ash_authentication, "~> 4.0"},
      {:assent, "~> 0.3.2", override: true},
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
      {:swoosh, "~> 1.16"},
      {:gen_smtp, "~> 1.3"},
      {:gettext, "~> 1.0"},
      {:slugify, "~> 1.3"},
      {:yaml_elixir, "~> 2.11"},
      {:telemetry, "~> 1.0"},
      {:igniter, "~> 0.6", optional: true}
    ]
  end
end
