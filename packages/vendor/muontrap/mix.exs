# SPDX-FileCopyrightText: None
#
# SPDX-License-Identifier: CC0-1.0

defmodule Mix.Tasks.Compile.MuontrapPort do
  @moduledoc false
  # A local dependency compiles on every Mix run, and `elixir_make` prints
  # `==> muontrap` and runs make each time. The port is rebuilt only when a
  # source is newer than it (`coding-loop/FR-513`).
  use Mix.Task.Compiler

  @impl Mix.Task.Compiler
  def run(args) do
    port = Path.join(Mix.Project.app_path(), "priv/muontrap")
    sources = [Path.join(__DIR__, "Makefile") | Path.wildcard(Path.join(__DIR__, "c_src/*"))]

    if current?(port, sources),
      do: {:noop, []},
      else: Mix.Tasks.Compile.ElixirMake.run(args)
  end

  @impl Mix.Task.Compiler
  def clean, do: Mix.Tasks.Compile.ElixirMake.clean()

  defp current?(port, sources) do
    case File.stat(port, time: :posix) do
      {:ok, %{mtime: built}} ->
        Enum.all?(sources, &(File.stat!(&1, time: :posix).mtime <= built))

      {:error, _} ->
        false
    end
  end
end

defmodule MuonTrap.MixProject do
  use Mix.Project

  @version "2.0.0"
  @source_url "https://github.com/fhunleth/muontrap"

  def project do
    [
      app: :muontrap,
      version: @version,
      elixir: "~> 1.11",
      description: "Keep your ports contained",
      source_url: @source_url,
      elixirc_paths: elixirc_paths(Mix.env()),
      docs: docs(),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      compilers: [:muontrap_port | Mix.compilers()],
      make_targets: ["all"],
      make_clean: ["clean"],
      dialyzer: [
        flags: [:missing_return, :extra_return, :unmatched_returns, :error_handling, :underspecs]
      ],
      package: package(),
      test_coverage: [tool: ExCoveralls]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application do
    [extra_applications: [:logger]]
  end

  def cli do
    [
      preferred_envs: %{
        docs: :docs,
        "hex.publish": :docs,
        "hex.build": :docs,
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.post": :test,
        "coveralls.html": :test,
        "coveralls.circle": :test
      }
    ]
  end

  defp deps() do
    [
      {:elixir_make, "~> 0.6", runtime: false},
      {:ex_doc, "~> 0.19", only: :docs, runtime: false},
      {:dialyxir, "~> 1.2", only: :dev, runtime: false},
      {:credo, "~> 1.5", only: :dev, runtime: false},
      {:excoveralls, "~> 0.17", only: :test, runtime: false}
    ]
  end

  defp docs do
    [
      extras: ["README.md"],
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url
    ]
  end

  defp package() do
    [
      files: [
        "CHANGELOG.md",
        "README.md",
        "lib",
        "c_src/*.[ch]",
        "c_src/Makefile",
        "Makefile",
        "mix.exs",
        "NOTICE",
        "LICENSES/*",
        "REUSE.toml"
      ],
      licenses: ["Apache-2.0"],
      links: %{
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md",
        "GitHub" => @source_url,
        "REUSE Compliance" => "https://api.reuse.software/info/github.com/fhunleth/muontrap"
      }
    ]
  end
end
