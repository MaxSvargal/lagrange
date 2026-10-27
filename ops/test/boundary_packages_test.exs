defmodule Ops.BoundaryPackagesTest do
  use ExUnit.Case, async: true

  alias Ops.DiffScope
  alias Ops.Gates.Runs

  @moduletag :tmp_dir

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
