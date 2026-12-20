# protects: the watch's delivery ends a waiting run whose change is archived on the base, or whose task is in neither its branch's tasks.md nor a recorded repair, with the reason, instead of parking it again.
defmodule Lagrange.Loop.DeliveryLeftTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Delivery}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  defp waiting!(root, task) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: "loop/c"},
        action: :start
      )
      |> Ash.update!(%{ask: "which table?"}, action: :park)

    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "the users table")
    run
  end

  defp deliver(root, run) do
    Delivery.deliver(root, run.id,
      agent: ScriptedAgent,
      agent_opts: [script: ScriptedAgent.start([%{run: fn _ -> flunk("a coder turn ran") end}])],
      check: fn _dir, _gate, _base, _opts -> flunk("a gate ran") end
    )
  end

  test "a run whose change is archived on the base ends with the reason", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    git!(root, ["branch", "loop/c"])
    File.mkdir_p!(Path.join(root, "openspec/changes/archive"))
    git!(root, ["mv", "openspec/changes/c", "openspec/changes/archive/2026-12-01-c"])
    git!(root, ["commit", "-q", "-m", "archive c"])
    run = waiting!(root, "1.1")

    assert {:ok, :withdrawn} = deliver(root, run)

    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask =~ "archived"
  end

  test "a run whose task left its branch's tasks.md with no repair ends with the reason",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    git!(root, ["branch", "loop/c"])
    run = waiting!(root, "3.1")

    assert {:ok, :withdrawn} = deliver(root, run)

    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask =~ "task 3.1 is in neither tasks.md of loop/c nor a recorded repair"
  end
end
