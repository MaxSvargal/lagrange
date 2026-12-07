defmodule LagrangeHosting.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_hosting,
      version: @version,
      test_ignore_filters: ["test/shares.exs", &String.starts_with?(&1, "test/fixtures/")],
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      gettext: [write_reference_line_numbers: false, sort_by_msgid: :case_sensitive],
      description:
        "Lagrange app hosting: environments, deployments, BEAM sandboxes, publish pipeline, per-app stores and payments, AI gateway and custom domains.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib test_kit priv mix.exs README.md CHANGELOG.md usage-rules.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md", "CHANGELOG.md", "usage-rules.md"]]
    ]
  end

  def application,
    do: [
      extra_applications: [:logger, :crypto, :ssl, :inets],
      env:
        [
          ash_domains: [Lagrange.Hosting, Lagrange.Hosting.Routing],
          lagrange_extensions: [optional: [Lagrange.Hosting.Extension]],
          lagrange_encapsulates: [ExSandbox, AshSandbox],
          tenant_lifecycle: [Lagrange.Hosting.TenantLifecycle]
        ] ++ given(Mix.env())
    ]

  defp given(:test) do
    generators = Lagrange.Hosting.Test.Generators

    [
      lagrange_given: [
        sandbox: {[], {Lagrange.Hosting.Test.Mechanism, :given_sandbox}},
        project: {[:tenant, :scope], {generators, :given_project}},
        environment: {[:tenant, :scope, :project], {generators, :given_environment}},
        deployment: {[:tenant, :scope, :project, :environment], {generators, :given_deployment}}
      ]
    ]
  end

  defp given(_env), do: []

  defp elixirc_paths(:test), do: ["lib", "test_kit", "dev/fakes", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev/fakes"]
  defp elixirc_paths(_), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test, optional: true},
      {:lagrange_gen, path: "../lagrange_gen", only: :test, runtime: false},
      {:lagrange_web_kit, path: "../lagrange_web_kit", only: :test, env: Mix.env()},
      {:lagrange_observability, path: "../lagrange_observability", env: Mix.env()},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_model_access, path: "../lagrange_model_access", env: Mix.env()},
      {:lagrange_payments, path: "../lagrange_payments", env: Mix.env()},
      {:payment_providers, path: "../payment_providers"},
      {:lagrange_app, path: "../lagrange_app"},
      {:lagrange_browser, path: "../lagrange_browser", env: Mix.env()},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_oban, "~> 0.10"},
      {:ash_sandbox, github: "FoundryStack/ash_sandbox", tag: "v0.2.1"},
      {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.14.1", override: true},
      {:oban, "~> 2.19"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_pubsub, "~> 2.1"},
      {:plug, "~> 1.16"},
      {:plug_crypto, "~> 2.0"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:finch, "~> 0.19"},
      {:mint, "~> 1.6"},
      {:rewrite, "~> 1.1"},
      {:sourceror, "~> 1.7"},
      {:slugify, "~> 1.3"},
      {:swoosh, "~> 1.16"},
      {:gen_smtp, "~> 1.3"},
      {:gettext, "~> 1.0"},
      {:muontrap, path: "../vendor/muontrap", override: true}
    ]
  end
end
