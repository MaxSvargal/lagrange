# protects: coding-loop/FR-599 a branch pushed to the mirror under the intake prefix joins the host's train
defmodule Lagrange.Loop.WatchTrainIntakeTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.{Inbox, Warm}

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)

  # The loop's checkout `root`, detached, whose `origin` is a bare mirror
  # with `main` and `green` at the fixture, and a person's clone of it.
  defp world(dir, files \\ %{}) do
    root = repo!(dir, %{}, config: "[land: [intake: \"train/\"]]", files: files)
    mirror = Path.join(dir, "mirror.git")
    person = Path.join(dir, "person")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["switch", "-q", "--detach"])
    git!(dir, ["clone", "-q", mirror, person])

    for {key, value} <- [
          {"user.email", "person@example.com"},
          {"user.name", "Person"},
          {"commit.gpgsign", "false"}
        ],
        do: git!(person, ["config", key, value])

    %{root: root, mirror: mirror, person: person, lanes: Path.join(dir, "worktrees")}
  end

  defp push!(w, branch, file, trailer) do
    git!(w.person, ["fetch", "-q", "origin"])
    git!(w.person, ["switch", "-q", "-C", branch, "origin/main"])
    write!(w.person, file, "work of #{branch}\n")
    git!(w.person, ["add", "-A"])
    git!(w.person, ["commit", "-q", "-m", "work\n\n" <> trailer])
    git!(w.person, ["push", "-q", "-f", "origin", branch])
    git!(w.person, ["rev-parse", "HEAD"])
  end

  defp watch(w), do: tick(w.root, worktrees: w.lanes, prepare: false)

  # The lander as its unit runs it, with a step runner that fails `train/y`'s prepush.
  defp lander(w) do
    Queue.run(w.root,
      steps: fn
        :prepush, %{"branch" => "train/y"}, _lane -> {:error, "test: 1 failure, 3 tests"}
        _step, _entry, _lane -> :ok
      end,
      prune: fn _root, _opts -> %{freed: 0} end
    )
  end

  defp mirror_heads(w), do: git!(w.mirror, ["for-each-ref", "--format=%(refname)", "refs/heads"])

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "train"))

  @tag scenario: "coding-loop/FR-599/S1"
  test "the unit that lands a pushed lane asks the check seats as a landing", %{dir: dir} do
    w = world(dir)
    push!(w, "train/x", "lib/x.ex", "Change: x")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    seen = Path.join(dir, "units")

    for {name, body} <- [
          {"systemd-run", "echo \"$*\" >> #{seen}"},
          {"systemctl", "exit 3"}
        ] do
      File.write!(Path.join(bin, name), "#!/bin/sh\n#{body}\n")
      File.chmod!(Path.join(bin, name), 0o755)
    end

    tick(w.root,
      worktrees: w.lanes,
      prepare: false,
      start: :unit,
      path: bin <> ":" <> System.get_env("PATH", "")
    )

    assert [unit] =
             seen
             |> File.read!()
             |> String.split("\n")
             |> Enum.filter(&(&1 =~ "gatehouse.land run"))

    assert unit =~ "--setenv LAGRANGE_MIX_CLASS=land"
  end

  @tag scenario: "coding-loop/FR-599/S1"
  test "coding-loop/FR-599/S1 a pushed lane is queued and landed", %{dir: dir} do
    w = world(dir)
    green = git!(w.mirror, ["rev-parse", "refs/heads/green"])
    head = push!(w, "train/x", "lib/x.ex", "Change: x")

    watch(w)

    assert [%{"branch" => "train/x", "change" => "x", "head" => ^head, "lane" => lane}] =
             Queue.queue(w.root)

    assert File.dir?(lane)
    assert_received {:started, "land", [], _}

    assert {:ok, [%{"outcome" => "landed", "merge" => merge}]} = lander(w)

    watch(w)

    assert git!(w.mirror, ["rev-parse", "refs/heads/main"]) == merge
    assert git!(w.mirror, ["rev-parse", "refs/heads/green"]) == green, "coding-loop/FR-10391"
    refute mirror_heads(w) =~ "refs/heads/train/x"
    refute File.exists?(lane)
    assert Queue.queue(w.root) == []
    assert items(w.root) == []
  end

  test "a landed entry whose origin push URL is not a path is returned at push, nothing pushed",
       %{dir: dir} do
    w = world(dir)
    old = git!(w.mirror, ["rev-parse", "refs/heads/main"])
    head = push!(w, "train/z", "lib/z.ex", "Change: z")

    watch(w)
    assert {:ok, [%{"outcome" => "landed"}]} = lander(w)
    git!(w.root, ["config", "remote.origin.pushurl", "ssh://git@example.invalid/x.git"])

    watch(w)

    assert git!(w.mirror, ["rev-parse", "refs/heads/main"]) == old
    assert git!(w.mirror, ["rev-parse", "refs/heads/green"]) == old
    assert git!(w.mirror, ["rev-parse", "refs/heads/train/z"]) == head
    assert [item] = items(w.root)
    assert item.data["step"] == "push"
    assert item.data["head"] == head
    assert item.reason =~ "ssh://git@example.invalid/x.git"
  end

  test "without a Change: trailer the change is the branch name after the prefix", %{dir: dir} do
    w = world(dir)
    push!(w, "train/no-trailer", "lib/n.ex", "Signed-off-by: Person <person@example.com>")

    watch(w)

    assert [%{"branch" => "train/no-trailer", "change" => "no-trailer"}] = Queue.queue(w.root)
  end

  @tag subject: "coding-loop/FR-599/warm-lane"
  test "a new train lane is seeded from the pool's warm seed of its lock", %{dir: dir} do
    w = world(dir, %{"mix.lock" => @lock, ".gitignore" => "deps/\n_build/\n"})
    src = Path.join(dir, "source")
    write!(src, "mix.lock", @lock)
    write!(src, "deps/dep_a/lib/a.ex", "a")
    write!(src, "_build/test/lib/dep_a/ebin/dep_a.app", "app")
    warm = Path.join(dir, "warm")
    key = Warm.key_of_dir(src)
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    push!(w, "train/x", "lib/x.ex", "Change: x")

    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: warm}
    tick(w.root, worktrees: w.lanes, prepare: false, slots: pool)

    assert [%{"branch" => "train/x", "lane" => lane}] = Queue.queue(w.root)
    assert File.read!(Path.join(lane, "_build/test/lib/dep_a/ebin/dep_a.app")) == "app"
    assert File.read!(Path.join(lane, "deps/dep_a/lib/a.ex")) == "a"
  end

  @tag scenario: "coding-loop/FR-599/S2"
  test "coding-loop/FR-599/S2 a returned lane opens one item", %{dir: dir} do
    w = world(dir)
    head = push!(w, "train/y", "lib/y.ex", "Change: y")

    watch(w)
    [%{"lane" => lane}] = Queue.queue(w.root)
    assert {:error, [%{"outcome" => "failed", "step" => "prepush"}]} = lander(w)

    watch(w)
    watch(w)

    assert [item] = items(w.root)
    assert item.change == "y"
    assert item.data["branch"] == "train/y"
    assert item.data["head"] == head
    assert item.data["step"] == "prepush"
    assert item.reason =~ "train/y"
    assert item.reason =~ String.slice(head, 0, 9)
    assert item.reason =~ "test: 1 failure"
    refute mirror_heads(w) =~ "refs/heads/train/y"
    refute File.exists?(lane)
    assert Queue.queue(w.root) == []

    again = push!(w, "train/y", "lib/y2.ex", "Change: y")
    watch(w)
    assert {:error, _} = lander(w)
    watch(w)

    assert [first, second] = items(w.root)
    assert first.id == item.id
    assert second.data["head"] == again
  end
end
