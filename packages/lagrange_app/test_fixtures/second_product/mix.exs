defmodule SecondProduct.MixProject do
  use Mix.Project

  def project do
    [
      app: :second_product,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: Path.join(root(), "mix.lock"),
      deps_path: System.get_env("MIX_DEPS_PATH") || Path.join(root(), "deps")
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp root(dir \\ __DIR__) do
    cond do
      File.regular?(Path.join(dir, "mix.lock")) and File.dir?(Path.join(dir, "packages")) -> dir
      Path.dirname(dir) == dir -> raise "no umbrella above #{__DIR__}"
      true -> root(Path.dirname(dir))
    end
  end

  defp deps do
    [
      {:lagrange_app, path: Path.join(root(), "packages/lagrange_app")},
      {:lagrange_test_kit, path: Path.join(root(), "packages/lagrange_test_kit"), only: :test},
      {:ash, "~> 3.0"},
      {:ecto_sql, "~> 3.12"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix, "~> 1.8"},
      {:jason, "~> 1.4"},
      {:oban, "~> 2.18"}
    ]
  end
end
