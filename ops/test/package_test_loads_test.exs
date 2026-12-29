defmodule Ops.PackageTestLoadsTest do
  @moduledoc "`verification/FR-1173`: precommit loads the test files of each package the diff changes."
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

  defp package(root, test) do
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "mix.exs"), @mix)
    File.write!(Path.join(dir, "lib/scratch.ex"), @root_module)

    File.write!(Path.join(dir, "test/test_helper.exs"), """
    File.write!("database", System.get_env("LAGRANGE_TEST_DB_NAME", ""))
    ExUnit.start()
    """)

    File.write!(Path.join(dir, "test/scratch_test.exs"), test)
    dir
  end

  defp test_file(ran, sigil) do
    """
    defmodule ScratchTest do
      use ExUnit.Case

      test "writes a marker" do
        File.write!(#{inspect(ran)}, #{sigil})
      end
    end
    """
  end

  # Three real `mix compile` runs of a scratch package in child processes; on a loaded gate
  # host each can take tens of seconds, so the default 60 s timed out 16 times in trains.
  @tag scenario: "verification/FR-1173/S1"
  @tag timeout: 600_000
  test "a warning in a test file fails the step naming the package, and no test runs",
       %{tmp_dir: root} do
    ran = Path.join(root, "ran")
    package(root, test_file(ran, "~S|a\\|b|"))

    error = assert_raise Mix.Error, fn -> Runs.boundary_packages(["packages/scratch"], root) end
    assert error.message =~ "packages/scratch"
    assert error.message =~ "using \\| to escape the closing of an uppercase sigil is deprecated"
    assert error.message =~ "test/scratch_test.exs:5"
    refute File.exists?(ran)
    assert File.read!(Path.join(root, "packages/scratch/database")) =~ ~r/_scratch\z/

    assert :ok = Runs.boundary_packages([], root)
    package(root, test_file(ran, "~S(a|b)"))
    assert :ok = Runs.boundary_packages(["packages/scratch"], root)
    refute File.exists?(ran)
  end

  @tag scenario: "verification/FR-1173/S2"
  test "a diff that changes only a test runs the step on its package" do
    assert DiffScope.plan("boundary.packages", ["packages/lagrange_host/test/a_test.exs"]) ==
             {:run, ["packages/lagrange_host"]}
  end
end
