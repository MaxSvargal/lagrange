defmodule LagrangeConsole.MixProject do
  use Mix.Project

  def project do
    [
      app: :lagrange_console,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      gettext: [write_reference_line_numbers: false, sort_by_msgid: :case_sensitive],
      deps: deps(),
      releases: [lagrange_console: [include_executables_for: [:unix]]]
    ]
  end

  def application, do: [extra_applications: [:logger]] ++ mod(Mix.env())

  defp mod(:test), do: []
  defp mod(_env), do: [mod: {LagrangeConsole.Application, []}]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:lagrange_resource, path: "../../packages/lagrange_resource", env: Mix.env()},
      {:lagrange_kernel, path: "../../packages/lagrange_kernel", env: Mix.env()},
      {:lagrange_engine, path: "../../packages/lagrange_engine", env: Mix.env()},
      {:lagrange_billing, path: "../../packages/lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../../packages/lagrange_storage", env: Mix.env()},
      {:lagrange_observability, path: "../../packages/lagrange_observability", env: Mix.env()},
      {:lagrange_model_access, path: "../../packages/lagrange_model_access", env: Mix.env()},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_html, "~> 4.1"},
      {:gettext, "~> 1.0"},
      {:telemetry, "~> 1.0"},
      {:phoenix_live_view, "~> 1.2"},
      {:jason, "~> 1.2"},
      {:bandit, "~> 1.5"},
      {:gatehouse_openspec, path: "../../packages/gatehouse_openspec"},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lazy_html, ">= 0.1.0", only: :test}
    ]
  end
end
