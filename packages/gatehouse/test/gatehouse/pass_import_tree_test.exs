defmodule Gatehouse.PassImportTreeTest do
  @moduledoc "A pass is imported by the tree of its commit, whatever the checkout holds (`testing/FR-1233`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.{Gates, PassImport}

  @remote %{target: "builder", path: "/srv/checkout"}

  setup %{tmp_dir: repo} do
    git = fn args ->
      {out, 0} = System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args], cd: repo)
      String.trim(out)
    end

    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -q -b main), ~w(add -A), ~w(commit -q -m a)], do: git.(args)
    commit = git.(~w(rev-parse HEAD))
    tree = git.(~w(rev-parse HEAD^{tree}))

    git.(~w(switch -q -c x))
    File.write!(Path.join(repo, "b.txt"), "b\n")
    git.(~w(add b.txt))
    git.(~w(commit -q -m b))
    File.write!(Path.join(repo, "a.txt"), "dirty\n")

    %{git: git, commit: commit, tree: tree}
  end

  defp remote_with(text),
    do: fn "builder", "/srv/checkout/_build/prepush.passed" -> {:ok, text} end

  @tag scenario: "testing/FR-1233/S1"
  test "a dirty checkout on another branch takes the pass of the commit's tree", %{
    tmp_dir: repo,
    git: git,
    commit: commit,
    tree: tree
  } do
    head = git.(~w(rev-parse HEAD))
    status = git.(~w(status --porcelain))

    runner = remote_with("prepush\t#{commit}\t#{tree}\n")
    assert {:ok, _} = PassImport.import_pass("prepush", commit, @remote, repo, runner: runner)

    assert Gates.passed?(:prepush, commit, repo)
    assert git.(~w(rev-parse HEAD)) == head
    assert git.(~w(branch --show-current)) == "x"
    assert git.(~w(status --porcelain)) == status
    assert File.read!(Path.join(repo, "a.txt")) == "dirty\n"
  end

  @tag scenario: "testing/FR-1233/S2"
  test "a remote tree that differs is refused naming both trees", %{
    tmp_dir: repo,
    commit: commit,
    tree: tree
  } do
    other = String.duplicate("d", 40)
    runner = remote_with("prepush\t#{commit}\t#{other}\n")

    assert {:error, message} =
             PassImport.import_pass("prepush", commit, @remote, repo, runner: runner)

    assert message =~ other
    assert message =~ tree
    refute File.exists?(Gates.ledger(:prepush, repo))
  end

  @tag scenario: "testing/FR-1233/S2"
  test "a commit the repository does not hold is refused", %{tmp_dir: repo} do
    runner = fn _, _ -> flunk("the remote was read") end
    missing = String.duplicate("e", 40)

    assert {:error, message} =
             PassImport.import_pass("prepush", missing, @remote, repo, runner: runner)

    assert message =~ "not a commit"
  end
end
