defmodule Lagrange.Loop.BaseFollowTest do
  # protects: coding-loop/FR-268 a local base follows its upstream by
  # fast-forward only.
  # protects: coding-loop/FR-318 a diverged local base is one inbox item.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Git, Inbox, Status}
  alias Lagrange.Loop.Store.Item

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
    write!(seed, ".gatehouse.exs", "[extensions: [Lagrange.Loop.Config], loop: []]\n")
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

    out =
      capture_io(:stderr, fn ->
        assert {:diverged, ^local, ^landed, 1, 1, ["lib/local.ex"]} =
                 Git.fetch_base(clone, "main")
      end)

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

  defp diverged!(dir) do
    {seed, clone, remote} = clone!(dir)
    start = Git.commit(clone, "main")
    one = commit!(clone, "lib/one.ex", "one")
    two = commit!(clone, "lib/two.ex", "two")
    landed = land!(seed, remote, "lib/landed.ex")
    %{clone: clone, start: start, one: one, two: two, landed: landed}
  end

  defp ticks(clone, n), do: capture_io(:stderr, fn -> for _ <- 1..n, do: tick(clone) end)

  defp diverged_items(clone) do
    Item
    |> Ash.Query.for_read(:keyed, %{repo_root: clone, key: "diverged:main"})
    |> Ash.read!()
  end

  defp open_diverged(clone),
    do: Enum.filter(Inbox.items(clone), &String.starts_with?(&1.key || "", "diverged:"))

  @tag scenario: "coding-loop/FR-318/S1"
  test "a diverged base is one item naming both sides", %{tmp_dir: dir} do
    d = diverged!(dir)

    ticks(d.clone, 2)

    assert [item] = open_diverged(d.clone)
    assert item.key == "diverged:main"
    assert item.reason =~ d.two
    assert item.reason =~ d.landed
    assert item.reason =~ "2 commits"
    assert item.reason =~ "1 commit"
    assert item.reason =~ "lib/one.ex"
    assert item.reason =~ "lib/two.ex"
    assert Git.commit(d.clone, "main") == d.two

    assert [line] =
             Status.report(d.clone) |> String.split("\n") |> Enum.filter(&(&1 =~ "diverged"))

    assert line =~ d.two and line =~ d.landed
  end

  @tag scenario: "coding-loop/FR-318/S2"
  test "the item closes when the divergence ends", %{tmp_dir: dir} do
    d = diverged!(dir)
    ticks(d.clone, 1)
    assert [_] = open_diverged(d.clone)

    git!(d.clone, ["reset", "-q", "--hard", d.start])
    ticks(d.clone, 1)

    assert Git.commit(d.clone, "main") == d.landed
    assert open_diverged(d.clone) == []
    assert [%{closed_at: %DateTime{}}] = diverged_items(d.clone)
    refute Status.report(d.clone) =~ "diverged"
  end
end
