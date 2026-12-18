# protects: coding-loop/FR-492 the watch starts first the changes the most work waits on, inherits priority down unmet dependencies, and status names where it came from
# protects: coding-loop/FR-10186 a product change starts before a tooling or platform change of its priority
defmodule Lagrange.Loop.WatchRankTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Status, Watch}

  @held "held by person: only changes with a priority start (hardening)"
  @limit "the machine's limit of 1 loops at once"

  defp row(id, priority, open \\ []) do
    %{
      id: id,
      status: "approved",
      planned: true,
      plan_ready: false,
      open: open,
      dangling: [],
      priority: priority,
      locks: [],
      apps: [],
      tasks: 1,
      specs: true
    }
  end

  defp ctx(overrides) do
    Map.merge(
      %{
        paused: nil,
        limit: nil,
        live: [],
        plan_approval: :auto,
        line_tasks: 0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(),
        planning: MapSet.new()
      },
      overrides
    )
  end

  defp ranked(rows, id), do: rows |> Watch.rank() |> Enum.find(&(&1.id == id))

  @tag scenario: "coding-loop/FR-492/S1"
  test "coding-loop/FR-492/S1 the blocker starts first" do
    rows = [
      row("a-blocker", nil),
      row("b-leaf", nil),
      row("c1", nil, ["a-blocker"]),
      row("c2", nil, ["c1"]),
      row("c3", nil, ["c2"])
    ]

    decision = Watch.decide(rows, ctx(%{limit: 1}))

    assert decision.start == [["a-blocker"]]
    assert {"b-leaf", @limit} in decision.waiting
    assert ranked(rows, "a-blocker").waiting == 3

    # The same tree where the id order and a count of direct dependents both
    # pick another change: three wait on z-blocker, two of them transitively,
    # two wait directly on m-hub, none on a-leaf.
    rows = [
      row("a-leaf", nil),
      row("m-hub", nil),
      row("z-blocker", nil),
      row("d1", nil, ["z-blocker"]),
      row("d2", nil, ["d1"]),
      row("d3", nil, ["d2"]),
      row("h1", nil, ["m-hub"]),
      row("h2", nil, ["m-hub"])
    ]

    decision = Watch.decide(rows, ctx(%{limit: 1}))

    assert decision.start == [["z-blocker"]]
    assert {"m-hub", @limit} in decision.waiting
    assert {"a-leaf", @limit} in decision.waiting
  end

  @tag scenario: "coding-loop/FR-492/S2"
  test "coding-loop/FR-492/S2 a person's priority still leads" do
    waiters = for i <- 1..10, do: row("w#{i}", nil, ["a"])
    rows = [row("a", 2), row("b", 1) | waiters]

    decision = Watch.decide(rows, ctx(%{limit: 1}))

    assert decision.start == [["b"]]
    assert {"a", @limit} in decision.waiting
    assert ranked(rows, "a").waiting == 10
  end

  @tag scenario: "coding-loop/FR-10186/S1"
  test "a product change starts before a tooling change of its priority at the limit" do
    rows = [Map.put(row("a", 1), :level, "process"), Map.put(row("b", 1), :level, "product")]

    decision = Watch.decide(rows, ctx(%{limit: 1}))

    assert decision.start == [["b"]]
    assert {"a", @limit} in decision.waiting
  end

  @tag scenario: "coding-loop/FR-492/S3"
  test "coding-loop/FR-492/S3 the blocker of a prioritized change starts under the hold",
       %{dir: dir} do
    rows = [row("x", 1, ["y"]), row("y", nil)]

    decision = Watch.decide(rows, ctx(%{unprioritized: @held}))

    assert decision.start == [["y"]]
    refute List.keymember?(decision.waiting, "y", 0)
    assert %{priority: nil, inherited: {1, "x"}} = ranked(rows, "y")
    assert %{priority: 1, inherited: nil} = ranked(rows, "x")
    assert Watch.rank(Watch.rank(rows)) == Watch.rank(rows)

    root =
      repo!(dir, %{
        "x" => planned("status: approved\npriority: 1\ndepends_on: [y]\n"),
        "y" => planned()
      })

    report = Status.report(root)

    assert report =~ "Approved:\n  y: 1 waiting, priority 1 from x\n  x: 0 waiting, priority 1\n"

    assert Lagrange.Loop.Orchestrator.brief(root, base: "main").body =~
             "approved:\n  y: 1 waiting, priority 1 from x\n  x: 0 waiting, priority 1\n"
  end

  @tag scenario: "coding-loop/FR-492/S4"
  test "coding-loop/FR-492/S4 a dependent whose cited ids have landed is not counted", %{
    dir: dir
  } do
    spec =
      "## ADDED Requirements\n\n### Requirement: `fixture-x/FR-101` - a rule\n\nThe system SHALL hold.\n"

    a = fn box ->
      planned("status: approved\n", %{
        spec: spec,
        tasks: "## 1. Work\n\n- [#{box}] 1.1 Build `fixture-x/FR-101`\n- [ ] 2.1 Polish\n"
      })
    end

    c =
      planned("status: approved\npriority: 1\ndepends_on: [a]\n", %{
        tasks: tasks(["1.1 Use `fixture-x/FR-101`"])
      })

    met = repo!(Path.join(dir, "met"), %{"a" => a.("x"), "c" => c})
    rows = Watch.read(met, Gatehouse.OpenSpec.settings(met))

    assert %{open: []} = ranked(rows, "c")
    assert %{waiting: 0, inherited: nil} = ranked(rows, "a")

    open = repo!(Path.join(dir, "open"), %{"a" => a.(" "), "c" => c})
    rows = Watch.read(open, Gatehouse.OpenSpec.settings(open))

    assert %{open: ["a"]} = ranked(rows, "c")
    assert %{waiting: 1, inherited: {1, "c"}} = ranked(rows, "a")
  end
end
