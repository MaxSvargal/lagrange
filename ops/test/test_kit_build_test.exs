defmodule Ops.TestKitBuildTest do
  @moduledoc """
  A package's test kit reaches a dependent product's test build and no
  production build (`testing/FR-928`). A scratch project stands in for the
  product: it depends on one package by path and is compiled in both
  environments.
  """
  use ExUnit.Case, async: false

  # protects: testing/FR-928
  # guards: a kit that compiles into a dependent's production build, or one a dependent's test build cannot find

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag slow: "compiles one package and its dependencies in test and in prod"
  @moduletag timeout: 1_800_000

  @root Path.expand("../..", __DIR__)
  @package Path.join(@root, "packages/lagrange_resource")
  @kit ["Elixir.Lagrange.TestKit.Source.beam", "Elixir.Lagrange.TestKit.PoolSize.beam"]

  defp scratch(tmp) do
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

  defp build(tmp, env) do
    build_path = Path.join(tmp, "_build/#{env}")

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

  @tag scenario: "testing/FR-928/S3"
  test "the test build finds the kit and the production build holds none of it", %{tmp_dir: tmp} do
    scratch(tmp)

    test_ebin = build(tmp, "test")
    assert Enum.all?(@kit, &File.regular?(Path.join(test_ebin, &1))), inspect(File.ls!(test_ebin))

    prod_ebin = build(tmp, "prod")
    assert File.dir?(prod_ebin)
    assert File.regular?(Path.join(prod_ebin, "lagrange_resource.app"))
    assert Path.wildcard(Path.join(prod_ebin, "Elixir.Lagrange.TestKit*")) == []
  end
end
