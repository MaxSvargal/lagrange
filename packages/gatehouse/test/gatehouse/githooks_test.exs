defmodule Gatehouse.GithooksTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Githooks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(root, args) do
    {out, 0} = System.cmd("git", args, cd: root)
    String.trim(out)
  end

  test "a checkout with no hooks path gets the shipped hooks", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])

    assert Githooks.install(root) == :ok
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
    assert File.exists?(Path.join(Githooks.dir(), "pre-push"))
  end

  # The relative half of testing/FR-1002/S1; the install test holds the alias and the task.
  @tag scenario: "testing/FR-1002/S1"
  test "hooks inside the checkout are written relative to its top level", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])
    hooks = Path.join(root, "deps/lagrange/packages/gatehouse/priv/githooks")
    File.mkdir_p!(hooks)
    app = Path.join(root, "apps/shop")
    File.mkdir_p!(app)

    assert Githooks.install(app, hooks) == :ok

    assert git!(root, ["config", "core.hooksPath"]) ==
             "deps/lagrange/packages/gatehouse/priv/githooks"

    assert Githooks.install(root, hooks) == :ok
  end

  test "the hooks directory is the resolved package's, read at run time" do
    assert Githooks.dir() == Path.join(File.cwd!(), "priv/githooks")
  end

  test "another checkout's gatehouse hooks are replaced", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])
    git!(root, ["config", "core.hooksPath", "/elsewhere/gatehouse/priv/githooks"])

    assert Githooks.install(root) == :ok
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
  end

  test "hooks of the repository's own are kept", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])
    File.mkdir_p!(Path.join(root, ".githooks"))
    git!(root, ["config", "core.hooksPath", ".githooks"])

    assert Githooks.install(root) == {:kept, ".githooks"}
    assert git!(root, ["config", "core.hooksPath"]) == ".githooks"
  end

  test "a held config lock neither blocks an installed hooks path nor a new one", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])
    assert Githooks.install(root) == :ok
    lock = Path.join(root, ".git/config.lock")
    File.write!(lock, "")

    assert Githooks.install(root) == :ok

    File.rm!(lock)
    git!(root, ["config", "--unset", "core.hooksPath"])
    File.write!(lock, "")

    release =
      Task.async(fn ->
        Process.sleep(300)
        File.rm!(lock)
      end)

    assert Githooks.install(root) == :ok
    Task.await(release)
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
  end

  test "two installs at once both succeed", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])

    assert 1..8
           |> Enum.map(fn _ -> Task.async(fn -> Githooks.install(root) end) end)
           |> Task.await_many(10_000) ==
             List.duplicate(:ok, 8)
  end

  @tag scenario: "testing/FR-1190/S3"
  test "a hooks path naming no directory gets the shipped hooks", %{tmp_dir: root} do
    git!(root, ["init", "-b", "main", "-q"])
    git!(root, ["config", "core.hooksPath", ".githooks"])

    assert Githooks.install(root) == :ok
    assert git!(root, ["config", "core.hooksPath"]) == Githooks.dir()
  end
end
