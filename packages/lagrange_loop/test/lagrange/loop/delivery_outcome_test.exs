defmodule Lagrange.Loop.DeliveryOutcomeTest do
  # protects: coding-loop/FR-462 every delivery of a recorded answer ends with
  # a recorded result, and one that waits for a free slot waits in line
  # without using up the decision's tries.
  # protects: coding-loop/FR-10180 a failed delivery retries with a backoff, then raises one harness item.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Delivery, Inbox, Runner}
  alias Lagrange.Loop.Store.{Event, Item, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  defp parked!(dir, next) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", @scr => "evidence"}} | List.wrap(next)
      ])

    [run] = runs(loop)

    {:ok, :decided, _} =
      Decide.decide(root, {:run, run.id}, "go on", person: "ann", surface: "cli")

    {root, run, script}
  end

  defp failures(root, run) do
    Event
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root and &1.task_run_id == run.id))
    |> Enum.filter(&(&1.kind == "delivery_failed"))
  end

  defp item(run) do
    Item |> Ash.read!() |> Enum.find(&(&1.target == "ask:" <> run.id and !&1.closed_at))
  end

  @tag scenario: "coding-loop/FR-462/S3"
  @tag subject: "coding-loop/FR-462/S3/a-wait-for-a-slot"
  test "a delivery whose answer raises records its failure and keeps the answer", %{dir: dir} do
    {root, run, script} = parked!(dir, %{run: fn _ -> raise "the agent CLI crashed" end})

    assert {:error, reason} =
             Delivery.deliver(root, String.slice(run.id, 0, 8),
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end,
               prepare: false
             )

    assert reason =~ "the agent CLI crashed"
    assert [failed] = failures(root, run)
    assert failed.data["reason"] =~ "the agent CLI crashed"
    assert item(run).decision == "go on"
  end

  test "a delivery that dies of a missing platform module leaves the run waiting and is delivered again",
       %{dir: dir} do
    gone = fn _ -> apply(Lagrange.Loop.NotInThisBuild, :check, []) end
    {root, run, script} = parked!(dir, [%{run: gone}, %{write: %{"lib/a.ex" => "a"}}])

    deliver = fn ->
      Delivery.deliver(root, String.slice(run.id, 0, 8),
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn d, _, _, _ -> check(d) end,
        prepare: false
      )
    end

    assert {:error, reason} = deliver.()
    assert reason =~ "module Lagrange.Loop.NotInThisBuild is not available"

    left = Ash.get!(TaskRun, run.id)
    assert {left.state, left.ask, left.ref} == {:waiting, run.ask, run.ref}
    assert [{_, %{decision: "go on"}} = rec] = Delivery.recorded(root)
    assert Delivery.due?(root, rec, DateTime.utc_now())

    assert {:ok, :converged} = deliver.()
    assert item(run) == nil
  end

  @tag scenario: "coding-loop/FR-462/S3"
  @tag subject: "coding-loop/FR-462/S3/a-raising-answer"
  test "a delivery that waits for a free slot waits in line and uses up no try", %{dir: dir} do
    {root, run, _script} = parked!(dir, %{write: %{"lib/a.ex" => "a"}})
    [{^run, rec_item}] = Enum.filter(Delivery.recorded(root), fn {r, _} -> r.id == run.id end)

    wait =
      "answer: no free slot of /pool in 30 minutes; run #{String.slice(run.id, 0, 8)} " <>
        "still waits on its ask, the answer kept"

    assert Runner.slot_wait?(wait)

    for _ <- 1..4,
        do: assert(Delivery.failed(root, {run, rec_item}, wait, waits: true) == :retry)

    assert item(run).decision == "go on"
    assert Delivery.failed(root, {run, rec_item}, "boom") == :retry
    assert Delivery.failed(root, {run, rec_item}, "boom") == :retry
    assert Delivery.failed(root, {run, rec_item}, "boom") == :reopened
    assert item(run).decision == nil
  end

  @tag scenario: "coding-loop/FR-10180/S1"
  test "a failed delivery is due again after a backoff and its last try raises one harness item",
       %{dir: dir} do
    {root, run, _script} = parked!(dir, %{write: %{"lib/a.ex" => "a"}})
    [{^run, rec_item}] = Enum.filter(Delivery.recorded(root), fn {r, _} -> r.id == run.id end)
    rec = {run, rec_item}
    now = DateTime.utc_now()

    assert Delivery.failed(root, rec, "ran past the wall bound of 180 minutes") == :retry
    assert Delivery.due?(root, rec, now)
    assert Delivery.failed(root, rec, "did not begin its turn within 15 minutes") == :retry
    refute Delivery.due?(root, rec, DateTime.utc_now())
    assert Delivery.due?(root, rec, DateTime.add(DateTime.utc_now(), 61))

    assert Delivery.failed(root, rec, "oom") == :reopened
    key = "harness:delivery:" <> String.slice(run.id, 0, 8)

    assert [%{addressee: "orchestrator", reason: reason}] =
             Enum.filter(Inbox.items(root), &(&1.key == key))

    assert reason =~ "was not delivered after 3 tries"
  end

  test "a delivery that fails twice on one cause raises one harness item and waits", %{dir: dir} do
    {root, run, _script} = parked!(dir, %{write: %{"lib/a.ex" => "a"}})
    [{^run, rec_item}] = Enum.filter(Delivery.recorded(root), fn {r, _} -> r.id == run.id end)
    rec = {run, rec_item}
    later = DateTime.add(DateTime.utc_now(), 3600)
    dead = fn cpu -> "Unchecked dependencies; Consumed #{cpu}s CPU time" end

    assert Delivery.failed(root, rec, dead.("1.2"), waits: true) == :retry
    assert Delivery.due?(root, rec, later)
    assert Delivery.failed(root, rec, dead.("3.4"), waits: true) == :retry
    refute Delivery.due?(root, rec, later)

    key = "harness:delivery:" <> String.slice(run.id, 0, 8)

    assert [%{addressee: "orchestrator", reason: reason}] =
             Enum.filter(Inbox.items(root), &(&1.key == key))

    assert reason =~ "failed twice on one cause: Unchecked dependencies"
    assert item(run).decision == "go on"
  end
end
