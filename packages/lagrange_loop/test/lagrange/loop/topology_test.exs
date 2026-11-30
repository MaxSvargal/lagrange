defmodule Lagrange.Loop.TopologyTest do
  # protects: testing/FR-1189 the watch, its loops, the landing and the green proof keep the topology's invariants under injected faults
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.World

  alias Lagrange.Loop.Test.World
  alias Lagrange.Loop.Watch

  @one %{"c" => planned("status: approved\n", %{spec: nil})}
  @two %{
    "a" => planned("status: approved\n", %{spec: nil}),
    "b" => planned("status: approved\n", %{spec: nil})
  }

  @tag scenario: "testing/FR-1189/S1"
  test "the watch killed during a coder turn leaves the loop in its unit to land", %{dir: dir} do
    w = step(World.new(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    w = w |> kill_watch() |> steps(2) |> release(run) |> steps(3)
    landed!(w, ["lib/c.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a red base: the change starts from green and lands", %{dir: dir} do
    w = World.new(dir, @one)
    push!(w, "lib/broken.ex", "NIGHT-FAIL\n")
    w |> steps(5) |> landed!(["lib/c.ex", "lib/broken.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a loop clone whose local main diverged from the mirror", %{dir: dir} do
    w = World.new(dir, @one, block: ["c"])
    tree = git!(w.root, ["rev-parse", "main^{tree}"])
    local = git!(w.root, ["commit-tree", tree, "-p", "main", "-m", "a local commit"])
    git!(w.root, ["update-ref", "refs/heads/main", local])
    w = step(w)
    [run] = Map.keys(w.blocked)
    w = w |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex"])
    assert {:error, _} = git(w.mirror, ["cat-file", "-e", local])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a gate that never answers keeps its loop live without orphaning it", %{dir: dir} do
    w = steps(World.new(dir, @one, gate: :hangs), 5)
    assert [%{loop: %{changes: ["c"]}}] = Watch.live(w.root)
    assert orphaned(w.root) == []
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a deploy during a coder turn: the clone moves and the watch restarts", %{dir: dir} do
    w = step(World.new(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    push!(w, "lib/person.ex", "defmodule Person do\nend\n")
    deploy!(w)
    w = w |> kill_watch() |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex", "lib/person.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "an origin fetched before the mirror moved", %{dir: dir} do
    w = step(World.new(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    push!(w, "lib/person.ex", "defmodule Person do\nend\n")
    w = w |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex", "lib/person.ex"])
  end

  # A landing that rewrites the mirror's main and leaves green behind.
  defp stub_landing(w, _unit) do
    git!(w.person, ["commit", "-q", "--amend", "-m", "Land c"])
    git!(w.person, ["push", "-q", "--force", "origin", "HEAD:main"])
  end

  @tag scenario: "testing/FR-1189/S2"
  test "a stub landing that pushes main without green fails the tick naming both shas",
       %{dir: dir} do
    w = World.new(dir, @one, unit: &stub_landing/2)
    green = git!(w.mirror, ["rev-parse", "green"])
    error = assert_raise ExUnit.AssertionError, fn -> step(w) end
    main = git!(w.mirror, ["rev-parse", "main"])
    refute main == green
    assert error.message =~ "after tick 1: the mirror's green is main or an ancestor of it"
    assert error.message =~ "(#{green} #{main})"
  end

  @tag scenario: "testing/FR-1189/S3"
  test "a red base and a stale origin: each change starts from green and lands proved",
       %{dir: dir} do
    w = World.new(dir, @two)
    green = git!(w.mirror, ["rev-parse", "green"])
    red = push!(w, "lib/broken.ex", "NIGHT-FAIL\n")
    refute git!(w.root, ["rev-parse", "refs/remotes/origin/main"]) == red

    w = steps(w, 3)

    turns = turns()
    assert Enum.sort(for {:turn, _, c, _, _} <- turns, do: c) == ["a", "b"]
    for {:turn, _, _, head, at} <- turns, do: assert(head == at)
    assert {:turn, _, _, ^green, _} = hd(turns)
    refute Enum.any?(loops(w.root), &(&1.outcome == :refused))

    checked = checks()

    landed =
      for l <- loops(w.root), e <- events(l, "landed") do
        assert {String.slice(l.id, 0, 8), e.data["tree"]} in checked
        assert e.data["pushed"] == true
        e.data["merge"]
      end

    assert length(landed) == 2
    main = git!(w.mirror, ["rev-parse", "main"])
    assert main in landed
    assert git!(w.mirror, ["rev-parse", "green"]) == main
    landed!(w, ["lib/a.ex", "lib/b.ex", "lib/broken.ex"])
  end
end
