defmodule Ops.BoundaryPackagesTest do
  use ExUnit.Case, async: true

  alias Ops.DiffScope
  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix """
  defmodule Scratch.MixProject do
    use Mix.Project

    def project do
      [
        app: :scratch,
        version: "0.0.0",
        compilers: [:boundary | Mix.compilers()],
        deps: [{:boundary, path: "#{Mix.Project.deps_paths().boundary}", runtime: false}]
      ]
    end
  end
  """

  @root_module """
  defmodule Scratch do
    use Boundary, top_level?: true, check: [in: false, out: false]
  end
  """

  @stray """
  defmodule Stray.Thing do
    def hi, do: :ok
  end
  """

  defp package(root, files) do
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "mix.exs"), @mix)
    for {name, text} <- files, do: File.write!(Path.join(dir, "lib/#{name}.ex"), text)
  end

  @tag subject: "verification/FR-089/S1"
  test "a module outside every boundary fails the step, naming it and its package",
       %{tmp_dir: root} do
    package(root, %{"scratch" => @root_module})
    assert :ok = Runs.boundary_packages([], root)

    package(root, %{"stray" => @stray})

    error = assert_raise Mix.Error, fn -> Runs.boundary_packages([], root) end
    assert error.message =~ "packages/scratch"
    assert error.message =~ "Stray.Thing"
  end

  @caller """
  defmodule Scratch.A do
    use Boundary, top_level?: true, deps: [Scratch.B]
  end

  defmodule Scratch.A.Caller do
    def call, do: Scratch.B.Secret.hi()
  end
  """

  @owner """
  defmodule Scratch.B do
    use Boundary, top_level?: true, exports: []
  end

  defmodule Scratch.B.Secret do
    def hi, do: :ok
  end
  """

  @violation [
    "packages/scratch:",
    "warning: forbidden reference to Scratch.B.Secret",
    "(module Scratch.B.Secret is not exported by its owner boundary Scratch.B)",
    "lib/caller.ex:6"
  ]

  @long_ago {{2000, 1, 1}, {0, 0, 0}}

  defp violating(root) do
    package(root, %{"scratch" => @root_module, "caller" => @caller, "owner" => @owner})
    Path.join(root, "packages/scratch")
  end

  defp assert_violation(root) do
    error = assert_raise Mix.Error, fn -> Runs.boundary_packages([], root) end
    for part <- @violation, do: assert(error.message =~ part)
  end

  defp beams(dir), do: Path.wildcard(Path.join(dir, "_build/test/lib/scratch/ebin/*.beam"))

  @tag subject: "testing/FR-1054/S1"
  test "a violation in an unchanged module is reported without recompiling the package",
       %{tmp_dir: root} do
    dir = violating(root)

    {_, 0} =
      System.cmd("mix", ["compile"],
        cd: dir,
        env: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}],
        stderr_to_stdout: true
      )

    for beam <- beams(dir), do: File.touch!(beam, @long_ago)

    assert_violation(root)

    assert beams(dir) != []
    for beam <- beams(dir), do: assert(File.stat!(beam).mtime == @long_ago, beam)
  end

  @tag subject: "testing/FR-1054/S2"
  test "with no build, or no stored references, the step compiles and reports the same call",
       %{tmp_dir: root} do
    dir = violating(root)

    assert_violation(root)

    File.rm!(Path.join(dir, "_build/test/lib/scratch/.mix/compile.boundary_references"))
    assert_violation(root)
  end

  @tag subject: "verification/FR-089/S2"
  test "a diff outside the packages skips the step; a package's lib runs it there" do
    assert DiffScope.plan("boundary.packages", ["README.md", "apps/axonn/lib/axonn.ex"]) == :skip

    assert DiffScope.plan("boundary.packages", [
             "packages/lagrange_engine/lib/lagrange/engine.ex",
             "packages/lagrange_engine/mix.exs"
           ]) == {:run, ["packages/lagrange_engine"]}

    assert DiffScope.plan("boundary.packages", ["ops/baselines/boundary_exemptions.tsv"]) ==
             {:run, []}
  end
end
