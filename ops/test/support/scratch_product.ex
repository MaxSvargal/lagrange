defmodule Ops.TestSupport.ScratchProduct do
  @moduledoc """
  A scratch project that stands in for a product depending on one package by
  path (`testing/FR-928`, `testing/FR-1337`). Each build goes to a build path
  under the caller's own directory, so two environments compile at once.
  """

  import ExUnit.Assertions

  @root Path.expand("../../..", __DIR__)
  @package Path.join(@root, "packages/lagrange_resource")

  @doc "The kit modules of `lagrange_resource`, as beam file names."
  def kit,
    do: [
      "Elixir.Lagrange.TestKit.Source.beam",
      "Elixir.Lagrange.TestKit.PoolSize.beam",
      "Elixir.Lagrange.Resource.Test.Transitions.beam",
      "Elixir.Lagrange.Resource.Test.Isolation.beam"
    ]

  @doc "Writes the scratch product into `tmp`."
  def scratch(tmp) do
    File.write!(Path.join(tmp, "mix.exs"), """
    defmodule ScratchProduct.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :scratch_product,
          version: "0.1.0",
          deps_path: #{inspect(Path.join(@root, "deps"))},
          lockfile: #{inspect(Path.join(@root, "mix.lock"))},
          deps: [{:lagrange_resource, path: #{inspect(@package)}, env: Mix.env()}]
        ]

      def application, do: [extra_applications: [:logger]]
    end
    """)

    File.mkdir_p!(Path.join(tmp, "lib"))
    File.write!(Path.join(tmp, "lib/scratch_product.ex"), "defmodule ScratchProduct, do: nil\n")
  end

  @doc "The build path of `env` under `tmp`."
  def build_path(tmp, env), do: Path.join(tmp, "_build/#{env}")

  @doc "Compiles the scratch product in `tmp` in `env` and returns the package's ebin."
  def build(tmp, env) do
    build_path = build_path(tmp, env)

    {output, status} =
      System.cmd("mix", ["do", "compile"],
        cd: tmp,
        env: [
          {"MIX_ENV", env},
          {"MIX_BUILD_PATH", build_path},
          {"MIX_BUILD_ROOT", nil},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")}
        ],
        stderr_to_stdout: true
      )

    assert status == 0, String.slice(output, -4000, 4000)
    Path.join(build_path, "lib/lagrange_resource/ebin")
  end
end
