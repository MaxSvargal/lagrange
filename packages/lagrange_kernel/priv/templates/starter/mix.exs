defmodule MyApp.MixProject do
  use Mix.Project

  def project do
    [
      app: :my_app,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  def cli, do: [preferred_envs: [precommit: :test, prepush: :test]]

  def application do
    [
      mod: {MyApp.Application, []},
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  MY_APP_LAGRANGE

  defp aliases do
    [
      precommit: ["gatehouse.run precommit"],
      prepush: ["gatehouse.run prepush"],
      test: "test --no-start"
    ]
  end

  defp deps do
    [
      MY_APP_DEPS
    ]
  end
end
