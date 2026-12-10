defmodule Gatehouse.OpenSpec.ChangeClaimTest do
  # protects: coding-loop/FR-2176 a claim the remote does not answer is deferred and the task commit goes ahead, while another holder still refuses it
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{ChangeClaim, LanePush}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp repo(root, remote_url) do
    git_init(root)
    config(root, [])
    put(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    put(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do it\n")
    commit(root, "base")
    git(root, ["checkout", "-q", "-b", "lane/a"])
    git(root, ["remote", "add", "server", remote_url])
  end

  defp deferred(root),
    do: Gatehouse.Events.read(root, with_test: true, kind: "claim_deferred")

  @tag scenario: "coding-loop/FR-2176/S1"
  test "a silent remote does not refuse the commit", %{tmp_dir: root} do
    repo(root, Path.join(root, "no-such-remote.git"))

    assert ChangeClaim.take(root, "openspec", "c") == :deferred
    assert [%{"data" => data}] = deferred(root)
    assert data == %{"change" => "c", "branch" => "lane/a", "remote" => "server"}
  end

  @tag scenario: "coding-loop/FR-2176/S2"
  test "another holder still refuses", %{tmp_dir: root} do
    remote = Path.join(root, "claims.git")
    git(root, ["init", "-q", "-b", "main", "--bare", remote])
    repo(root, remote)

    git(root, ["checkout", "-q", "-b", "lane/b"])
    assert ChangeClaim.take(root, "openspec", "c") == :ok

    git(root, ["checkout", "-q", "lane/a"])
    assert {:error, message} = ChangeClaim.take(root, "openspec", "c")
    assert message =~ "lane/b"
    assert deferred(root) == []
  end

  test "the lane push takes a deferred claim before it pushes", %{tmp_dir: root} do
    remote = Path.join(root, "claims.git")
    repo(root, Path.join(root, "not-yet.git"))
    assert ChangeClaim.take(root, "openspec", "c") == :deferred

    git(root, ["init", "-q", "-b", "main", "--bare", remote])
    git(root, ["remote", "set-url", "server", remote])

    assert :ok = LanePush.claim_deferred(root)
    assert {out, 0} = System.cmd("git", ["ls-remote", remote, "refs/claims/c"], cd: root)
    assert out =~ "refs/claims/c"
  end
end
