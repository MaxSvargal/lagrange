defmodule Gatehouse.AtomicFileTest do
  use ExUnit.Case, async: true

  alias Gatehouse.AtomicFile

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a write replaces an existing file and leaves no temporary", %{tmp_dir: dir} do
    path = Path.join(dir, "state")
    File.write!(path, "old")

    assert AtomicFile.write!(path, ["ne", "w"]) == :ok
    assert File.read!(path) == "new"
    assert File.ls!(dir) == ["state"]
  end

  test "a write makes the missing directory", %{tmp_dir: dir} do
    path = Path.join(dir, "a/b/state")

    AtomicFile.write!(path, "x")

    assert File.read!(path) == "x"
  end

  test "a failed rename raises and leaves no temporary behind", %{tmp_dir: dir} do
    path = Path.join(dir, "taken")
    File.mkdir_p!(Path.join(path, "inside"))

    assert {:error, _reason} = AtomicFile.write(path, "x")
    assert_raise File.Error, fn -> AtomicFile.write!(path, "x") end
    assert File.ls!(dir) == ["taken"]
  end
end
