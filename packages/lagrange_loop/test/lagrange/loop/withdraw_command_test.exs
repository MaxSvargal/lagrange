# protects: coding-loop/FR-739 one run is withdrawn by command
defmodule Lagrange.Loop.WithdrawCommandTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "withdraw runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  defp waiting_run!(root, change, id) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    started =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "1.1",
          branch: "loop/#{change}"
        },
        action: :start
      )

    # The scenarios name runs by an id prefix, which no action accepts.
    Lagrange.Loop.Repo.query!("UPDATE task_runs SET id = $1 WHERE id = $2", [
      Ecto.UUID.dump!(id),
      Ecto.UUID.dump!(started.id)
    ])

    run =
      TaskRun
      |> Ash.get!(id)
      |> Ash.update!(%{ask: "which table holds the rows of #{change}?"}, action: :park)

    Ash.create!(
      Item,
      %{
        repo_root: root,
        kind: "question",
        addressee: "orchestrator",
        change: change,
        task: "1.1",
        reason: run.ask,
        target: "ask:" <> run.id
      },
      action: :hold
    )

    run
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp open_asks(run),
    do: Enum.filter(Ash.read!(Item), &(&1.target == "ask:" <> run.id and !&1.closed_at))

  @tag scenario: "coding-loop/FR-739/S1"
  test "withdraw ends one waiting run with the reason and closes its ask", %{dir: dir} do
    root = repo!(dir, %{})
    run = waiting_run!(root, "c", "3f2a1b07-0000-4000-8000-000000000001")

    out = loop!(root, ["withdraw", "3f2a", "--reason", "landed by hand"])

    assert out =~ "3f2a1b07"
    assert out =~ "withdrawn: landed by hand"
    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask == "withdrawn: landed by hand"
    assert open_asks(run) == []
  end

  @tag scenario: "coding-loop/FR-739/S2"
  test "an ambiguous or ended prefix is refused and changes nothing", %{dir: dir} do
    root = repo!(dir, %{})
    a = waiting_run!(root, "a", "3f000001-0000-4000-8000-000000000001")
    b = waiting_run!(root, "b", "3f000002-0000-4000-8000-000000000002")
    failed = waiting_run!(root, "d", "9c41d2e0-0000-4000-8000-000000000003")
    Ash.update!(failed, %{ask: "the coder crashed"}, action: :fault)

    error = assert_raise Mix.Error, fn -> loop!(root, ["withdraw", "3f"]) end
    assert error.message =~ "3f000001"
    assert error.message =~ "3f000002"

    error = assert_raise Mix.Error, fn -> loop!(root, ["withdraw", "9c"]) end
    assert error.message =~ "no waiting run matched 9c"

    assert Ash.get!(TaskRun, a.id).state == :waiting
    assert Ash.get!(TaskRun, b.id).state == :waiting
    assert Ash.get!(TaskRun, failed.id).ask == "the coder crashed"
    assert [_] = open_asks(a)
    assert [_] = open_asks(b)
  end
end
