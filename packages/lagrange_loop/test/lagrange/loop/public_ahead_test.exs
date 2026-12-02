# protects: deployment/FR-1936 the watch reads the public main, keeps one orchestrator item while it holds commits the mirror lacks, pushes one train branch per public commit, and records a failed fetch without an item
defmodule Lagrange.Loop.PublicAheadTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  defp commit!(dir, path) do
    write!(dir, path, "#{path}\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", path])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp configure!(dir) do
    for {key, value} <- [
          {"user.email", "person@example.com"},
          {"user.name", "Person"},
          {"commit.gpgsign", "false"}
        ],
        do: git!(dir, ["config", key, value])
  end

  # The loop's checkout on `main` tracking the mirror `fixture.git` at B, and a
  # public repository at C; A is their merge base, with two commits only on
  # the public side and three only on the mirror's.
  defp world(dir, opts \\ []) do
    public = opts[:public] || Path.join(dir, "public.git")
    root = repo!(dir, %{}, config: "[public: #{inspect(public)}]")
    mirror = Path.join(dir, "fixture.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    a = git!(root, ["rev-parse", "HEAD"])

    if opts[:public] == nil do
      git!(dir, ["clone", "-q", "--bare", mirror, public])
      work = Path.join(dir, "public-work")
      git!(dir, ["clone", "-q", public, work])
      configure!(work)
      commit!(work, "p1")
      commit!(work, "p2")
      git!(work, ["push", "-q", "origin", "main"])
    end

    for path <- ~w(m1 m2 m3), do: commit!(root, path)
    git!(root, ["push", "-q", "origin", "main"])

    %{root: root, mirror: mirror, public: public, a: a, b: git!(root, ["rev-parse", "HEAD"])}
  end

  defp items(root),
    do: root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "public-ahead:"))

  defp repo_events(root, kind) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^kind)
    |> Ash.read!()
  end

  defp trains(mirror) do
    mirror
    |> git(["for-each-ref", "--format=%(refname:short)", "refs/heads/train/"])
    |> elem(1)
    |> String.split("\n", trim: true)
  end

  @tag scenario: "deployment/FR-1936/S1"
  test "public commits open one item and one train branch", %{dir: dir} do
    w = world(dir)
    c = git!(w.public, ["rev-parse", "main"])

    tick(w.root)
    tick(w.root)

    assert [item] = items(w.root)
    assert item.key == "public-ahead:fixture"
    assert item.addressee == "orchestrator"
    for sha <- [c, w.b, w.a], do: assert(item.reason =~ sha, item.reason)
    assert item.data["public_only"] == 2
    assert item.data["mirror_only"] == 3

    assert trains(w.mirror) == ["train/public-" <> String.slice(c, 0, 12)]
    assert length(repo_events(w.root, "public_train")) == 1
  end

  @tag scenario: "deployment/FR-1936/S2"
  test "an item closes when the mirror holds the public commit", %{dir: dir} do
    w = world(dir)
    tick(w.root)
    assert [_] = items(w.root)

    git!(w.root, ["merge", "-q", "--no-edit", "refs/public/main"])
    git!(w.root, ["push", "-q", "origin", "main"])
    tick(w.root)

    assert items(w.root) == []
    assert length(repo_events(w.root, "public_train")) == 1
    assert length(trains(w.mirror)) == 1
  end

  @tag scenario: "deployment/FR-1936/S3"
  test "a failed public fetch is recorded, not an item", %{dir: dir} do
    w = world(dir, public: Path.join(dir, "missing/public.git"))

    tick(w.root)

    assert [event] = repo_events(w.root, "public_check")
    assert event.data["repo"] == "fixture"
    assert event.data["reason"] != ""
    assert items(w.root) == []
    assert trains(w.mirror) == []
  end
end
