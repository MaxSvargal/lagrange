# protects: coding-loop/FR-1644 a host whose landings do not push keeps a diverged base and asks once; coding-loop/FR-12417 every commit the runner makes heals, and one item names what stops it; coding-loop/FR-1645 the runner's commits carry Loop-Run and the heal requires it
defmodule Lagrange.Loop.HealUnpushedTest do
  use Lagrange.Loop.Case, async: false, reason: "captures the standard error of the whole VM"

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.Event

  # The loop's checkout `root` on `main` with the `loop:` settings `config`,
  # tracking `origin/main` of a bare mirror, and a person's clone of the
  # mirror that lands upstream commits.
  defp world(dir, config) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    mirror = Path.join(dir, "mirror.git")
    person = Path.join(dir, "person")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    git!(dir, ["clone", "-q", mirror, person])

    for {key, value} <- [
          {"user.email", "person@example.com"},
          {"user.name", "Person"},
          {"commit.gpgsign", "false"}
        ],
        do: git!(person, ["config", key, value])

    %{root: root, person: person, lanes: Path.join(dir, "worktrees")}
  end

  defp commit!(dir, path, message) do
    write!(dir, path, "#{path}\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", message])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp upstream!(w, paths) do
    git!(w.person, ["pull", "-q", "--ff-only"])
    for path <- paths, do: commit!(w.person, path, "upstream #{path}")
    git!(w.person, ["push", "-q", "origin", "main"])
    git!(w.person, ["rev-parse", "HEAD"])
  end

  defp watch(w),
    do: capture_io(:stderr, fn -> tick(w.root, worktrees: w.lanes, prepare: false) end)

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp open(root, prefix),
    do: Enum.filter(Inbox.items(root), &String.starts_with?(&1.key || "", prefix))

  defp refs(root, prefix),
    do:
      root
      |> git!(["for-each-ref", "--format=%(refname)", prefix])
      |> String.split("\n", trim: true)

  defp healed(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "base_healed"))
  end

  @tag scenario: "coding-loop/FR-1644/S1"
  test "coding-loop/FR-1644/S1 a host without push keeps the base and asks once", %{dir: dir} do
    w = world(dir, "[]")
    local = commit!(w.root, "lib/one.ex", "work on lib/one.ex\n\nChange: c\nLoop-Run: r1")
    upstream!(w, ["lib/u1.ex"])

    watch(w)
    watch(w)

    assert Git.commit(w.root, "main") == local
    assert refs(w.root, "refs/heads/heal/") == []
    assert refs(w.root, "refs/loop/diverged/") == []
    assert Queue.queue(w.root) == []
    assert healed(w.root) == []
    assert open(w.root, "diverged:") == []

    assert [item] = open(w.root, "heal_unpushed:")
    assert item.key == "heal_unpushed:main"
    assert item.addressee == "person"
    assert item.reason =~ "push:"
    assert item.reason =~ String.slice(local, 0, 7)
  end

  @tag scenario: "coding-loop/FR-1644/S2"
  test "coding-loop/FR-1644/S2 a host with push heals as before", %{dir: dir} do
    w = world(dir, "[push: true]")
    commit!(w.root, "lib/one.ex", "work on lib/one.ex\n\nChange: c\nLoop-Run: r1")
    up = upstream!(w, ["lib/u1.ex"])

    watch(w)

    assert Git.commit(w.root, "main") == up
    assert [_] = healed(w.root)
    assert [_] = Queue.queue(w.root)
    assert open(w.root, "heal_unpushed:") == []
  end

  @tag scenario: "coding-loop/FR-1645/S1"
  test "coding-loop/FR-1645/S1 a person commit as the runner's git user is not healed",
       %{dir: dir} do
    w = world(dir, "[push: true]")
    local = commit!(w.root, "lib/person.ex", "person work on lib/person.ex\n\nChange: c")
    upstream!(w, ["lib/u1.ex"])

    watch(w)

    assert Git.commit(w.root, "main") == local
    assert healed(w.root) == []
    assert Queue.queue(w.root) == []
    assert [item] = open(w.root, "diverged:")
    assert item.key == "diverged:main"
    assert item.addressee == "person"
    assert item.reason =~ String.slice(local, 0, 7)
  end

  # guards: coding-loop/FR-12417
  @tag scenario: "coding-loop/FR-12417/S1"
  test "a landing's own commit without a change is healed as the runner's", %{dir: dir} do
    w = world(dir, "[push: true]")
    commit!(w.root, "lib/task.ex", "work on lib/task.ex\n\nChange: c\nLoop-Run: r1")
    commit!(w.root, "api.snapshot", "api: regenerate package snapshots\n\nLoop-Run: r1")
    up = upstream!(w, ["lib/u1.ex"])

    watch(w)

    assert Git.commit(w.root, "main") == up
    assert [_] = healed(w.root)
    assert [_] = Queue.queue(w.root)
    assert apart(w.root) == []
  end

  # guards: coding-loop/FR-12417
  @tag scenario: "coding-loop/FR-12417/S2"
  test "a base the heal keeps is named by one item, which closes with the divergence",
       %{dir: dir} do
    w = world(dir, "[push: true]")
    commit!(w.root, "lib/person.ex", "person work on lib/person.ex")
    upstream!(w, ["lib/u1.ex"])

    watch(w)
    watch(w)
    assert [%{key: "diverged:main"}] = apart(w.root)

    git!(w.root, ["pull", "-q", "--no-rebase", "--no-edit", "origin", "main"])
    watch(w)
    assert apart(w.root) == []
  end

  # guards: coding-loop/FR-12417
  @tag scenario: "coding-loop/FR-12417/S3"
  test "a base with no upstream set is named once and closes with the divergence", %{dir: dir} do
    w = world(dir, "[push: true]")
    git!(w.root, ["branch", "--unset-upstream", "main"])
    commit!(w.root, "lib/person.ex", "person work on lib/person.ex")
    upstream!(w, ["lib/u1.ex"])

    watch(w)
    commit!(w.root, "lib/more.ex", "more person work")
    watch(w)
    assert [%{key: "unfollowed:main", reason: reason}] = apart(w.root)
    assert reason =~ Git.commit(w.root, "main")

    git!(w.root, ["pull", "-q", "--no-rebase", "--no-edit", "origin", "main"])
    watch(w)
    assert apart(w.root) == []
  end

  defp apart(root), do: Enum.filter(Inbox.items(root), &(&1.kind in ~w(diverged unpushed)))

  @tag scenario: "coding-loop/FR-1645/S3"
  test "coding-loop/FR-1645/S3 a watch commit without a change is healed as the runner's",
       %{dir: dir} do
    w = world(dir, "[push: true]")
    commit!(w.root, "lib/task.ex", "work on lib/task.ex\n\nChange: c\nLoop-Run: r1")
    commit!(w.root, "mix.lock", "Move the Lagrange pin\n\nLoop-Run: watch")
    up = upstream!(w, ["lib/u1.ex"])

    watch(w)

    assert Git.commit(w.root, "main") == up
    assert [_] = healed(w.root)
    assert [entry] = Queue.queue(w.root)
    assert entry["change"] == "c"
    assert open(w.root, "diverged:") == []
  end

  @tag scenario: "coding-loop/FR-1645/S3"
  test "coding-loop/FR-1645/S3 a commit the watch makes carries Loop-Run: watch", %{dir: dir} do
    w = world(dir, "[push: true]")
    :ok = Git.put_run("r1")
    watch(w)

    write!(w.root, "lib/pin.ex", "pin\n")
    git!(w.root, ["add", "-A"])

    Git.with_run("watch", fn ->
      {:ok, _} =
        Git.run(w.root, ["commit", "-q", "-m", "Move the Lagrange pin"], env: Git.runner_env())
    end)

    assert git!(w.root, ["log", "-1", "--format=%(trailers:key=Loop-Run,valueonly)"]) =~ "watch"
    assert {"GATEHOUSE_LOOP_RUN", "r1"} in Git.runner_env()
  end

  @tag scenario: "coding-loop/FR-1645/S2"
  test "coding-loop/FR-1645/S2 a task commit carries the run trailer", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    test = self()

    capture_io(fn ->
      assert {{:ok, _, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
      send(test, {:loop, loop})
    end)

    assert_received {:loop, loop}
    run = String.slice(loop.id, 0, 8)

    runs =
      root
      |> git!([
        "log",
        "--format=%(trailers:key=Loop-Run,valueonly)%x1f%(trailers:key=Task,valueonly)%x1e",
        "main..#{branch(loop)}"
      ])
      |> String.split("\x1e", trim: true)
      |> Enum.map(&(&1 |> String.split("\x1f") |> Enum.map(fn v -> String.trim(v) end)))

    assert [run, "1.1"] in runs
  end
end
