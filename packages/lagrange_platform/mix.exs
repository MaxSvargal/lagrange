defmodule LagrangePlatform.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_platform,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Compatibility package: depends on lagrange_kernel, lagrange_billing and " <>
          "lagrange_storage for products that still name lagrange_platform.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(mix.exs README.md CHANGELOG.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md", "CHANGELOG.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, ">= 0.0.0"}
    ]
  end
end
