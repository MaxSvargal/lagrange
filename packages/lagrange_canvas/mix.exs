defmodule LagrangeCanvas.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_canvas,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The design document fold: a person's canvas edits applied to HTML, and their vocabulary.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:jason, "~> 1.2"},
      {:lazy_html, "~> 0.1"},
      {:stream_data, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end
end
