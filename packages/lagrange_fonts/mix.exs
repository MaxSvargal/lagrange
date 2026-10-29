defmodule LagrangeFonts.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_fonts,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "Deprecated: the fonts modules live in `lagrange_site`. Removed after 2026-12-31.",
      package: [licenses: ["MIT"], links: %{}, files: ~w(mix.exs README.md CHANGELOG.md LICENSE)]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp deps, do: [{:lagrange_site, path: "../lagrange_site", env: Mix.env()}]
end
