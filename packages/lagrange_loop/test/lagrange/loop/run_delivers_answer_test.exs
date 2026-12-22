# protects: coding-loop/FR-1509 a run delivers a recorded answer before it holds a change on its run; coding-loop/FR-10473 a live loop takes its own runs' answers in the slot it holds
defmodule Lagrange.Loop.RunDeliversAnswerTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Inbox}
  alias Lagrange.Loop.Store.TaskRun

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  @note %{
    "partial" => true,
    "done" => "half the lot",
    "not_done" => "the other half",
    "learned" => "lots are keyed by sku",
    "fragile" => "nothing",
    "next" => "write the rest"
  }

  defp root!(dir) do
    repo!(
      dir,
      %{"x" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Build the lot\n- [ ] 2.2 Then\n"}},
      config: @budget
    )
  end

  # A first loop whose task 2.1 overflows and parks on its ask.
  defp parked!(root) do
    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["x"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: @note}
      ])

    [run] = Inbox.waiting(root)
    {run, loop}
  end

  @tag scenario: "coding-loop/FR-1509/S1"
  test "a run resumes a decided ask with no watch running", %{dir: dir} do
    root = root!(dir)
    {run, loop} = parked!(root)

    assert {:ok, :decided, _} =
             Decide.decide(root, {:run, run.id}, "split", person: "ann", surface: "cli")

    assert [_] = Inbox.waiting(root)

    steps = [
      %{write: %{"lib/b.ex" => "b"}},
      %{write: %{"lib/a.ex" => "done"}},
      %{write: %{"lib/a.ex" => "a"}}
    ]

    {{:ok, _outcome, again}, _script} = run_loop(root, ["x"], steps, loop: loop)

    refute Ash.get!(TaskRun, run.id).state == :waiting
    refute Enum.any?(events(again, "held"), &(&1.data["run"] == run.id))
  end

  @tag scenario: "coding-loop/FR-1509/S2"
  test "an unanswered ask still holds its change", %{dir: dir} do
    root = root!(dir)
    {run, loop} = parked!(root)

    {{:ok, :waiting, again}, script} = run_loop(root, ["x"], [], loop: loop)

    assert ScriptedAgent.requests(script) == []
    assert [held] = events(again, "held")
    assert held.data["run"] == run.id
    assert held.data["reason"] == "waits on #{String.slice(run.id, 0, 8)}"
    assert Ash.get!(TaskRun, run.id).state == :waiting
  end

  @tag scenario: "coding-loop/FR-10473/S4"
  test "a live loop takes its own run's answer between tasks, in its one slot", %{dir: dir} do
    root = root!(dir)
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: nil}

    decide = fn _req ->
      [run] = Inbox.waiting(root)

      {:ok, :decided, _} =
        Decide.decide(root, {:run, run.id}, "go on", person: "ann", surface: "cli")
    end

    steps = [
      %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: @note},
      %{run: decide, write: %{"lib/b.ex" => "b"}},
      %{write: %{"lib/a.ex" => "done"}}
    ]

    {{:ok, outcome, loop}, _script} = run_loop(root, ["x"], steps, slots: pool)

    assert outcome == :converged
    assert Enum.map(runs(loop), & &1.state) == [:converged, :converged]
    assert [%{data: %{"answer" => "go on"}}] = events(loop, "answered")
    assert events(loop, "slot_waiting") == []
  end
end
