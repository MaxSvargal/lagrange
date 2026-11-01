defmodule MyApp.MixProject do
  use Mix.Project

  def project do
    [
      app: :my_app,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: deps(),
      package: [files: ~w(lib mix.exs README.md CHANGELOG.md usage-rules.md)]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp deps do
    [
      MY_APP_DEPS
    ]
  end
end
