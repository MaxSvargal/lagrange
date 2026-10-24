defmodule Axonn.Ops.MixProject do
  use Mix.Project

  def project do
    [
      app: :axonn_ops,
      version: "0.1.0",
      build_path: "../_build",
      config_path: "../config/config.exs",
      deps_path: "../deps",
      lockfile: "../mix.lock",
      elixir: "~> 1.18",
      elixirc_paths: ["lib"],
      deps: deps()
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp deps do
    [
      {:gatehouse, path: "../packages/gatehouse", only: [:dev, :test], runtime: false},
      {:gatehouse_openspec, path: "../packages/gatehouse_openspec", only: [:dev, :test], runtime: false},
      {:axonn_gen, path: "../packages/axonn_gen", only: [:dev, :test], runtime: false}
    ]
  end
end
