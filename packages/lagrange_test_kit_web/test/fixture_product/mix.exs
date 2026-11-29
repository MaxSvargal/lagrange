defmodule FixtureProduct.MixProject do
  use Mix.Project

  def project do
    [
      app: :fixture_product,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: false,
      deps: deps(),
      lockfile: Path.expand("../../../../mix.lock", __DIR__),
      deps_path: Path.expand("../../../../deps", __DIR__)
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp deps do
    [
      {:lagrange_resource, path: "../../../lagrange_resource", env: Mix.env()},
      {:lagrange_test_kit, path: "../../../lagrange_test_kit", only: :test},
      {:lagrange_test_kit_web,
       path: "../../../lagrange_test_kit_web", env: Mix.env(), only: :test}
    ]
  end
end
