defmodule Gatehouse.TemplateLockTest do
  use ExUnit.Case, async: true

  alias Gatehouse.TemplateLock

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp lock(path, boundary) do
    File.mkdir_p!(Path.dirname(path))

    File.write!(path, """
    %{
      "ash": {:hex, :ash, "3.37.2", "x", [:mix], [], "hexpm", "y"},
      "boundary": {:hex, :boundary, "#{boundary}", "x", [:mix], [], "hexpm", "y"}
    }
    """)
  end

  @tag subject: "Gatehouse.TemplateLock.run/1"
  test "a drifted boundary fails the step and an aligned one passes", %{tmp_dir: root} do
    lock(Path.join(root, "mix.lock"), "0.12.0")
    lock(Path.join(root, "deps/lagrange/mix.lock"), "0.10.4")

    assert {:error, message} = TemplateLock.run(root)
    assert message =~ "boundary"
    assert message =~ "0.12.0"
    assert message =~ "0.10.4"
    assert message =~ "mix deps.update boundary"

    lock(Path.join(root, "deps/lagrange/mix.lock"), "0.12.0")
    assert TemplateLock.run(root) == :ok
  end

  @tag subject: "Gatehouse.TemplateLock.run/1"
  test "a product without deps/lagrange passes", %{tmp_dir: root} do
    lock(Path.join(root, "mix.lock"), "0.12.0")
    assert TemplateLock.run(root) == :ok
  end
end
