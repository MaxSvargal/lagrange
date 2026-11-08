# protects: coding-loop/FR-233 the hold unprioritized starts only changes with a priority, in the watch and not in a person's run
defmodule Lagrange.Loop.PriorityHoldTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Status, Watch}
  alias Lagrange.Loop.Store.Hold

  @held "held by person: only changes with a priority start (hardening)"

  defp row(id, priority, overrides \\ %{}) do
    Map.merge(
      %{
        id: id,
        status: "approved",
        planned: true,
        plan_ready: false,
        open: [],
        dangling: [],
        priority: priority,
        locks: [],
        apps: [],
        tasks: 1,
        specs: true
      },
      overrides
    )
  end

  defp ctx(overrides \\ %{}) do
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

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  @tag scenario: "coding-loop/FR-233/S1"
  test "coding-loop/FR-233/S1 a hold skips a change with no priority and starts the prioritized one" do
    rows = [row("a", nil), row("b", 2), row("c", 1)]

    decision = Watch.decide(rows, ctx(%{unprioritized: @held}))

    assert decision.start == [["c"], ["b"]]
    assert decision.waiting == [{"a", @held}]
  end

  @tag scenario: "coding-loop/FR-233/S2"
  test "coding-loop/FR-233/S2 with no hold, a change with no priority starts after the prioritized ones" do
    rows = [row("a", nil), row("b", 2)]

    assert Watch.decide(rows, ctx()).start == [["b"], ["a"]]
    assert Watch.decide(rows, ctx(%{unprioritized: nil})).start == [["b"], ["a"]]
  end

  @tag scenario: "coding-loop/FR-233/S3"
  test "coding-loop/FR-233/S3 a plan run follows the hold: a change with no priority is not planned" do
    rows = [
      row("a", nil, %{planned: false, status: "draft"}),
      row("b", 1, %{planned: false, status: "draft"})
    ]

    held = Watch.decide(rows, ctx(%{plan_approval: :person, unprioritized: @held}))
    open = Watch.decide(rows, ctx(%{plan_approval: :person}))

    assert held.plan == ["b"]
    assert open.plan == ["b", "a"]
  end

  @tag scenario: "coding-loop/FR-233/S4"
  test "coding-loop/FR-233/S4 pause and resume round-trip: status and the inbox show the hold, resume starts the rest",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "plain" => planned(),
        "first" => planned("status: approved\npriority: 1\n")
      })

    assert loop!(root, ["pause", "--unprioritized", "--reason", "hardening"]) =~
             "resume --unprioritized"

    held = tick(root)
    assert held.start == [["first"]]
    assert [{"plain", reason}] = held.waiting
    assert reason =~ "held by person" and reason =~ "hardening"
    assert Enum.any?(Inbox.items(root), &(&1.change == "plain" and &1.reason == reason))
    assert Status.report(root) =~ ~r/Holds:\n  unprioritized: set by person: hardening/

    assert loop!(root, ["resume"]) =~ "lifted 0"
    assert tick(root).start == []
    assert loop!(root, ["resume", "--unprioritized", "--by", "orchestrator"]) =~ "lifted 1"

    assert Hold
           |> Ash.read!()
           |> Enum.filter(&(&1.target == "unprioritized" and is_nil(&1.lifted_at))) == []

    refute Status.report(root) =~ "Holds:"

    assert tick(root).start == [["plain"]]
  end

  @tag scenario: "coding-loop/FR-233/S5"
  test "coding-loop/FR-233/S5 a person's run starts a change with no priority under the hold",
       %{dir: dir} do
    root = repo!(dir, %{"plain" => %{tasks: tasks(["1.1 One"]), meta: "status: approved\n"}})
    loop!(root, ["pause", "--unprioritized"])

    assert {{:ok, :converged, _}, _} = run_loop(root, ["plain"], [%{write: %{"lib/a.ex" => "a"}}])
  end
end
