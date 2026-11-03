defmodule Ops.Gates.RunsTest do
  use ExUnit.Case, async: true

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

  @broken """
  defmodule Scratch do
    use Boundary, top_level?: true, check: [in: false, out: false]
    def hi, do: missing_on_purpose()
  end
  """

  @tag subject: "testing/FR-924/S1"
  test "a package that does not compile fails the boundary step and is named", %{tmp_dir: root} do
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "mix.exs"), @mix)
    File.write!(Path.join(dir, "lib/scratch.ex"), @broken)

    error = assert_raise Mix.Error, fn -> Runs.boundary_packages([], root) end

    assert error.message =~ "packages/scratch: does not compile"
    assert error.message =~ "missing_on_purpose"
  end
end
