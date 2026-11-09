defmodule Lagrange.Ops.MixProject do
  use Mix.Project

  def project do
    [
      app: :lagrange_ops,
      version: "0.1.0",
      config_path: "../config/config.exs",
      deps_path: "../deps",
      lockfile: "../mix.lock",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps()
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:gatehouse, path: "../packages/gatehouse", only: [:dev, :test], runtime: false},
      {:gatehouse_openspec,
       path: "../packages/gatehouse_openspec", only: [:dev, :test], runtime: false},
      {:lagrange_gen, path: "../packages/lagrange_gen", only: [:dev, :test], runtime: false},
      {:lagrange_host, path: "../packages/lagrange_host", only: [:dev, :test], runtime: false},
      {:lagrange_test_kit,
       path: "../packages/lagrange_test_kit", only: [:dev, :test], runtime: false},
      {:igniter, "~> 0.6", optional: true}
    ]
  end
end
