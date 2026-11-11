defmodule Lagrange.Loop.BaseFollowTest do
  # protects: coding-loop/FR-268 a local base follows its upstream by
  # fast-forward only.
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Lagrange.Loop.Case, only: [git!: 2, write!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.Git

  defp user!(repo) do
    git!(repo, ["config", "user.email", "loop@example.com"])
    git!(repo, ["config", "user.name", "Loop"])
    git!(repo, ["config", "commit.gpgsign", "false"])
  end

  defp commit!(repo, path, body) do
    write!(repo, path, body)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", path])
    Git.commit(repo, "HEAD")
  end

  defp clone!(dir) do
    remote = Path.join(dir, "remote.git")
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    git!(dir, ["init", "-q", "--bare", "-b", "main", remote])
    git!(seed, ["init", "-q", "-b", "main"])
    user!(seed)
    commit!(seed, "lib/app.ex", "app")
    git!(seed, ["push", "-q", remote, "main"])
    git!(dir, ["clone", "-q", remote, "clone"])
    clone = Path.join(dir, "clone")
    user!(clone)
    {seed, clone, remote}
  end

  defp land!(seed, remote, path) do
    sha = commit!(seed, path, path)
    git!(seed, ["push", "-q", remote, "main"])
    sha
  end

  defp fetch(clone), do: capture_io(:stderr, fn -> assert :ok = Git.fetch_base(clone, "main") end)

  @tag scenario: "coding-loop/FR-268/S1"
  test "a base behind its upstream is fast-forwarded", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    landed = land!(seed, remote, "lib/landed.ex")

    assert fetch(clone) == ""
    assert Git.commit(clone, "main") == landed
    assert File.read!(Path.join(clone, "lib/landed.ex")) == "lib/landed.ex"
    assert Git.changed(clone) == []
  end

  @tag scenario: "coding-loop/FR-268/S2"
  test "a base equal to its upstream is left alone", %{tmp_dir: dir} do
    {_seed, clone, _remote} = clone!(dir)
    before = Git.commit(clone, "main")

    assert fetch(clone) == ""
    assert Git.commit(clone, "main") == before
  end

  @tag scenario: "coding-loop/FR-268/S2"
  test "a base ahead of its upstream keeps its local commit", %{tmp_dir: dir} do
    {_seed, clone, _remote} = clone!(dir)
    local = commit!(clone, "lib/local.ex", "local")

    assert fetch(clone) == ""
    assert Git.commit(clone, "main") == local
  end

  @tag scenario: "coding-loop/FR-268/S3"
  test "a diverged base is kept and both commits are named", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    local = commit!(clone, "lib/local.ex", "local")
    landed = land!(seed, remote, "lib/landed.ex")

    out = fetch(clone)

    assert Git.commit(clone, "main") == local
    assert [line] = String.split(out, "\n", trim: true)
    assert line =~ local and line =~ landed and line =~ "diverged"
    refute File.exists?(Path.join(clone, "lib/landed.ex"))
  end

  @tag scenario: "coding-loop/FR-268/S4"
  test "a dirty checkout is not merged", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    before = Git.commit(clone, "main")
    land!(seed, remote, "lib/landed.ex")
    write!(clone, "lib/app.ex", "edited")

    out = fetch(clone)

    assert Git.commit(clone, "main") == before
    assert File.read!(Path.join(clone, "lib/app.ex")) == "edited"
    assert out =~ "main"
  end

  @tag scenario: "coding-loop/FR-268/S5"
  test "a base not checked out is fast-forwarded as a ref", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    git!(clone, ["checkout", "-q", "--detach", "main"])
    head = Git.commit(clone, "HEAD")
    landed = land!(seed, remote, "lib/landed.ex")

    assert fetch(clone) == ""
    assert Git.commit(clone, "main") == landed
    assert Git.commit(clone, "HEAD") == head
  end

  @tag scenario: "coding-loop/FR-268/S5"
  test "a base checked out in another worktree is left to that worktree", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    before = Git.commit(clone, "main")
    git!(clone, ["worktree", "add", "-q", "-b", "lane", Path.join(dir, "lane")])
    land!(seed, remote, "lib/landed.ex")

    fetch(Path.join(dir, "lane"))

    assert Git.commit(clone, "main") == before
    assert Git.commit(clone, "origin/main") != before
  end

  test "a base written remote/branch is fetched from that remote", %{tmp_dir: dir} do
    {seed, clone, remote} = clone!(dir)
    before = Git.commit(clone, "main")
    landed = land!(seed, remote, "lib/landed.ex")

    assert :ok = Git.fetch_base(clone, "origin/main")
    assert Git.commit(clone, "origin/main") == landed
    assert Git.commit(clone, "main") == before
  end
end
