defmodule Ops.SurfaceStepTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @checked """
  defmodule Scratch do
    use Boundary, top_level?: true, deps: [Scratch.Core]
  end
  """

  @switched_off """
  defmodule Scratch.Core do
    use Boundary, top_level?: true, check: [in: false, out: false]
  end
  """

  defp project(root, files) do
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([boundary: [apps: "packages/*"]]\n))
    dir = Path.join(root, "packages/scratch")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "mix.exs"), "")

    for {path, text} <- files do
      file = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, text)
    end
  end

  @tag subject: "platform/FR-144/S3"
  test "a package module whose boundary is switched off fails the step, naming the file",
       %{tmp_dir: root} do
    project(root, %{"lib/scratch.ex" => @checked})
    assert :ok = Runs.switched_off_boundaries(root)

    project(root, %{"lib/scratch/core.ex" => @switched_off})

    error = assert_raise Mix.Error, fn -> Runs.switched_off_boundaries(root) end
    assert error.message =~ "packages/scratch/lib/scratch/core.ex"
    refute error.message =~ "packages/scratch/lib/scratch.ex"
  end
end
