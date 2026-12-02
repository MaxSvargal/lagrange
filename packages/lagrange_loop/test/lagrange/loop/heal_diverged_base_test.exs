# protects: coding-loop/FR-881 the watch rebuilds the runner's own local-only commits on the mirror and keeps the old tip; coding-loop/FR-882 a run started during a divergence takes the upstream; coding-loop/FR-883 a divergence the watch cannot heal is one person item with its age, closed once healed
defmodule Lagrange.Loop.HealDivergedBaseTest do
  use Lagrange.Loop.Case, async: false, reason: "captures the standard error of the whole VM"

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.Event

  @pre [validate: &__MODULE__.valid/2]

  def valid(_root, _change), do: :ok

  # The loop's checkout `root` on `main` with `push: true` (`coding-loop/FR-1644`),
  # tracking `origin/main` of a bare mirror, and a person's clone of the
  # mirror that lands upstream commits.
  defp world(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[push: true]")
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

    %{root: root, mirror: mirror, person: person, lanes: Path.join(dir, "worktrees")}
  end

  defp commit!(dir, path, message, env \\ []) do
    write!(dir, path, "#{path}\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", message], env)
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp runner!(w, path), do: commit!(w.root, path, "work on #{path}\n\nChange: c\nLoop-Run: r1")

  defp person_local!(w, path),
    do:
      commit!(w.root, path, "person work on #{path}", [
        {"GIT_AUTHOR_NAME", "Person"},
        {"GIT_AUTHOR_EMAIL", "person@example.com"}
      ])

  defp upstream!(w, paths) do
    git!(w.person, ["pull", "-q", "--ff-only"])
    for path <- paths, do: commit!(w.person, path, "upstream #{path}")
    git!(w.person, ["push", "-q", "origin", "main"])
    git!(w.person, ["rev-parse", "HEAD"])
  end

  defp watch(w, opts \\ []),
    do: capture_io(:stderr, fn -> tick(w.root, [worktrees: w.lanes, prepare: false] ++ opts) end)

  defp repo_events(root, kind) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == kind))
  end

  defp kept(root),
    do:
      root
      |> git!(["for-each-ref", "--format=%(objectname)", "refs/loop/diverged/"])
      |> String.split("\n", trim: true)

  defp open_diverged(root),
    do: Enum.filter(Inbox.items(root), &String.starts_with?(&1.key || "", "diverged:"))

  defp healed!(dir) do
    w = world(dir)
    one = runner!(w, "lib/one.ex")
    two = runner!(w, "lib/two.ex")
    up = upstream!(w, ["lib/u1.ex", "lib/u2.ex", "lib/u3.ex"])
    watch(w)
    Map.merge(w, %{one: one, two: two, up: up})
  end

  @tag scenario: "coding-loop/FR-881/S1"
  test "coding-loop/FR-881/S1 runner commits are rebuilt and the base follows the mirror",
       %{dir: dir} do
    w = healed!(dir)

    assert Git.commit(w.root, "main") == w.up
    assert kept(w.root) == [w.two]

    assert [%{data: %{"old" => old, "upstream" => up, "branch" => branch}}] =
             repo_events(w.root, "base_healed")

    assert {old, up} == {w.two, w.up}
    assert Git.ancestor?(w.root, w.up, branch)

    assert git!(w.root, ["log", "--reverse", "--format=%s", "#{w.up}..#{branch}"]) ==
             "work on lib/one.ex\nwork on lib/two.ex"

    assert [%{"branch" => ^branch, "change" => "c"}] = Queue.queue(w.root)
    assert open_diverged(w.root) == []
  end

  @tag scenario: "coding-loop/FR-881/S2"
  test "coding-loop/FR-881/S2 the old tip is never lost", %{dir: dir} do
    w = healed!(dir)
    [%{"branch" => branch, "lane" => lane}] = Queue.queue(w.root)

    git!(w.root, ["worktree", "remove", "--force", lane])
    git!(w.root, ["branch", "-D", branch])
    git!(w.root, ["reflog", "expire", "--expire=now", "--all"])
    git!(w.root, ["gc", "-q", "--prune=now"])

    assert {:ok, _} = git(w.root, ["cat-file", "-e", w.two])
    assert kept(w.root) == [w.two]
  end

  @tag scenario: "coding-loop/FR-882/S1"
  test "coding-loop/FR-882/S1 a run started during a divergence takes the upstream",
       %{dir: dir} do
    w = world(dir)
    local = person_local!(w, "lib/person.ex")
    up = upstream!(w, ["lib/landed.ex"])
    git!(w.root, ["fetch", "-q", "origin"])
    test = self()

    step = %{
      write: %{"lib/a.ex" => "a"},
      run: fn r ->
        send(
          test,
          {:seen,
           Enum.filter(~w(lib/landed.ex lib/person.ex), &File.exists?(Path.join(r.cwd, &1)))}
        )
      end
    }

    capture_io(fn ->
      assert {{:ok, _, loop}, _} =
               run_loop(w.root, ["c"], [step], preflight: @pre, env: %{}, base: "main")

      send(test, {:loop, loop})
    end)

    assert_received {:seen, ["lib/landed.ex"]}
    assert_received {:loop, loop}
    assert [%{data: data}] = events(loop, "loop_started")
    assert {data["local"], data["upstream"]} == {local, up}
    assert Git.commit(w.root, "main") == local
  end

  @tag scenario: "coding-loop/FR-883/S1"
  test "coding-loop/FR-883/S1 a person's commit keeps the base and asks the person",
       %{dir: dir} do
    w = world(dir)
    local = person_local!(w, "lib/person.ex")
    upstream!(w, ["lib/landed.ex"])
    now = DateTime.utc_now()

    watch(w, now: now)
    watch(w, now: DateTime.add(now, 3600, :second))

    assert [item] = open_diverged(w.root)
    assert item.addressee == "person"
    assert item.reason =~ local
    assert item.reason =~ "Person <person@example.com>"
    assert item.reason =~ "1 h"
    assert Git.commit(w.root, "main") == local
    assert kept(w.root) == []
    assert repo_events(w.root, "base_healed") == []
  end

  @tag scenario: "coding-loop/FR-883/S1"
  test "coding-loop/FR-883/S1 a runner commit that conflicts keeps the base and asks the person",
       %{dir: dir} do
    w = world(dir)
    local = commit!(w.root, "lib/same.ex", "work on lib/same.ex\n\nChange: c")
    git!(w.person, ["pull", "-q", "--ff-only"])
    write!(w.person, "lib/same.ex", "other\n")
    git!(w.person, ["add", "-A"])
    git!(w.person, ["commit", "-q", "-m", "upstream lib/same.ex"])
    git!(w.person, ["push", "-q", "origin", "main"])

    watch(w)

    assert [item] = open_diverged(w.root)
    assert item.addressee == "person"
    assert item.reason =~ "conflict"
    assert Git.commit(w.root, "main") == local
    assert Queue.queue(w.root) == []
    assert repo_events(w.root, "base_healed") == []
  end

  @tag scenario: "coding-loop/FR-883/S2"
  test "coding-loop/FR-883/S2 the item closes when the base is healed", %{dir: dir} do
    w = world(dir)
    person_local!(w, "lib/person.ex")
    upstream!(w, ["lib/landed.ex"])
    watch(w)
    assert [_] = open_diverged(w.root)

    git!(w.root, ["pull", "-q", "--no-rebase", "--no-edit", "origin", "main"])
    git!(w.root, ["push", "-q", "origin", "main"])
    watch(w)

    assert open_diverged(w.root) == []
  end
end
