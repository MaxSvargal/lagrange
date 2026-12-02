# protects: coding-loop/FR-736 a decided ask never outlives the ask it answered
defmodule Lagrange.Loop.StaleDecisionTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Decide, Delivery}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  # A run of change `name` waiting on its ask, its loop ended `waiting`.
  defp waiting_run!(root, name) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [name], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: name, task: "1.1", branch: "loop/#{name}"},
      action: :start
    )
    |> Ash.update!(%{ask: "which table holds the rows of #{name}?"}, action: :park)
  end

  defp record!(root, run, text) do
    assert {:ok, :decided, _} =
             Decide.decide(root, {:run, run.id}, text, person: "ann", surface: "cli")
  end

  defp item(run) do
    [item] =
      Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))

    item
  end

  defp failures(run) do
    Event
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "delivery_failed")
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-736/S1"
  test "a run that asked again takes a new answer", %{dir: dir} do
    root = repo!(dir, %{})
    run = waiting_run!(root, "c")
    record!(root, run, "the rows table")

    run
    |> Ash.update!(%{}, action: :resume)
    |> Ash.update!(%{ask: run.ask}, action: :park)

    tick(root)

    refute_received {:started, "deliver", _, _}

    assert %{decision: nil, reason: "which table holds the rows of c?", closed_at: nil} =
             item(run)

    record!(root, run, "the id column")
    assert %{decision: "the id column", decided_by: "ann"} = item(run)
  end

  @tag scenario: "coding-loop/FR-736/S2"
  test "a run left running by a dead delivery fails it three times and ends failed", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    run = waiting_run!(root, "c")
    record!(root, run, "go on")
    :ok = Delivery.started(root, {run, item(run)}, "99999999")
    run = Ash.update!(run, %{}, action: :resume)

    for _ <- 1..3, do: tick(root)

    assert [_, _, _] = failures(run)

    assert Enum.all?(
             failures(run),
             &(&1.data["reason"] == "its run was left running by delivery 99999999")
           )

    assert Ash.get!(TaskRun, run.id).state == :failed
    item = item(run)
    assert item.closed_at
    assert item.data["closed"] == "its run is failed"
  end

  @tag scenario: "coding-loop/FR-736/S3"
  test "a live delivery is left alone", %{dir: dir} do
    root = repo!(dir, %{})
    run = waiting_run!(root, "c")
    record!(root, run, "go on")
    :ok = Delivery.started(root, {run, item(run)}, System.pid())
    run = Ash.update!(run, %{}, action: :resume)

    tick(root)

    assert failures(run) == []
    assert Ash.get!(TaskRun, run.id).state == :running
    assert %{decision: "go on", closed_at: nil} = item(run)
  end
end
