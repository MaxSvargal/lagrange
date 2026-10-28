defmodule Gatehouse.GithooksTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Githooks

  @moduletag :tmp_dir

  defp git!(root, args) do
    {out, 0} = System.cmd("git", args, cd: root)
    String.trim(out)
  end

  test "a checkout with no hooks path gets the shipped hooks", %{tmp_dir: root} do
    git!(root, ["init", "-q"])

    assert Githooks.install(root) == :ok
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
    assert File.exists?(Path.join(Githooks.dir(), "pre-push"))
  end

  test "another checkout's gatehouse hooks are replaced", %{tmp_dir: root} do
    git!(root, ["init", "-q"])
    git!(root, ["config", "core.hooksPath", "/elsewhere/gatehouse/priv/githooks"])

    assert Githooks.install(root) == :ok
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
  end

  test "hooks of the repository's own are kept", %{tmp_dir: root} do
    git!(root, ["init", "-q"])
    git!(root, ["config", "core.hooksPath", ".githooks"])

    assert Githooks.install(root) == {:kept, ".githooks"}
    assert git!(root, ["config", "core.hooksPath"]) == ".githooks"
  end

end
