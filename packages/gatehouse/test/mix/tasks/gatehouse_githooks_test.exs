defmodule Mix.Tasks.Gatehouse.GithooksCheckTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Githooks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp hooked(root, path) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    if path, do: {_, 0} = System.cmd("git", ["config", "core.hooksPath", path], cd: root)
  end

  @tag subject: "testing/FR-925/S2"
  test "a hook path into another checkout fails and names both paths", %{tmp_dir: root} do
    other = "/elsewhere/lagrange/packages/gatehouse/priv/githooks"
    hooked(root, other)

    assert {:error, finding} = Githooks.check(root)
    assert finding =~ other
    assert finding =~ Path.basename(root)
  end

  test "a relative path that climbs out of the checkout fails", %{tmp_dir: root} do
    hooked(root, "../lagrange/packages/gatehouse/priv/githooks")

    assert {:error, _finding} = Githooks.check(root)
  end

  test "an absolute path inside the checkout fails, for its linked worktrees", %{tmp_dir: root} do
    hooked(root, Path.join(root, ".githooks"))

    assert {:error, _finding} = Githooks.check(root)
  end

  test "a relative path inside and an unset path pass", %{tmp_dir: root} do
    hooked(root, nil)
    assert Githooks.check(root) == :ok

    hooked(root, "deps/gatehouse/priv/githooks")
    assert Githooks.check(root) == :ok
  end
end
