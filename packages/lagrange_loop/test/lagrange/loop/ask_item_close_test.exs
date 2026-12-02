# protects: coding-loop/FR-737 an ask item of a run that cannot take an answer is closed
defmodule Lagrange.Loop.AskItemCloseTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "decide runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  defp waiting_run!(root, change) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/#{change}"},
      action: :start
    )
    |> Ash.update!(%{ask: "which table holds the rows of #{change}?"}, action: :park)
  end

  # The open item that holds the decision on `run`'s ask.
  defp ask_item!(root, run) do
    Ash.create!(
      Item,
      %{
        repo_root: root,
        kind: "question",
        addressee: "orchestrator",
        change: run.change,
        task: run.task,
        reason: run.ask,
        target: "ask:" <> run.id
      },
      action: :hold
    )
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  @tag scenario: "coding-loop/FR-737/S1"
  test "decide on the ask item of a failed run closes it with the reason", %{dir: dir} do
    root = repo!(dir, %{})
    run = waiting_run!(root, "c")
    item = ask_item!(root, run)
    Ash.update!(run, %{ask: "the coder crashed"}, action: :fault)

    out = loop!(root, ["decide", String.slice(item.id, 0, 8), "yes"])

    assert out =~ "its run is failed"
    item = Ash.get!(Item, item.id)
    assert item.closed_at
    assert item.decision == nil
    assert item.data["closed"] == "its run is failed"
  end

  @tag scenario: "coding-loop/FR-737/S2"
  test "the tick closes the ask items of ended and gone runs and keeps a waiting one", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    [withdrawn, converged, gone, waiting] = for c <- ~w(a b d e), do: waiting_run!(root, c)
    items = for run <- [withdrawn, converged, gone, waiting], do: ask_item!(root, run)

    Inbox.withdraw_run(root, withdrawn, "the task moved")
    converged |> Ash.update!(%{}, action: :resume) |> Ash.update!(%{}, action: :converge)
    Ash.destroy!(gone)

    tick(root)

    [withdrawn_item, converged_item, gone_item, waiting_item] =
      Enum.map(items, &Ash.get!(Item, &1.id))

    assert withdrawn_item.closed_at
    assert withdrawn_item.data["closed"] == "its run was withdrawn: the task moved"
    assert converged_item.closed_at
    assert converged_item.data["closed"] == "its run is converged"
    assert gone_item.closed_at
    assert gone_item.data["closed"] == "its run is gone"
    assert waiting_item.closed_at == nil
    refute Map.has_key?(waiting_item.data, "closed")
  end
end
