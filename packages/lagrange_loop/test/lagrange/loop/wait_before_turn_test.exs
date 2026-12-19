defmodule Lagrange.Loop.WaitBeforeTurnTest do
  # protects: coding-loop/FR-10400 a task whose last stop waited on a change or a
  # task still unmet at the base gets no turn until the base meets it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  @done %{"done" => "a", "fragile" => "nothing", "next" => "nothing"}

  defp waited!(root, change, task, hold) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: change,
        task: task,
        kind: "verdict",
        data: %{"task" => task, "verdict" => "held", "hold" => hold, "blocked_kind" => "x"}
      },
      action: :record
    )
  end

  @tag scenario: "coding-loop/FR-10400/S1"
  test "an unmet wait starts no turn; archived on the base it runs", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 One"])},
        "other-change" => %{tasks: tasks(["1.1 Two"])}
      })

    waited!(root, "c", "1.1", "change:other-change")

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [])

    assert ScriptedAgent.requests(script) == []
    assert [%{data: %{"reason" => reason}}] = events(loop, "skipped")
    assert reason =~ "waits on change:other-change"

    File.mkdir_p!(Path.join(root, "openspec/changes/archive"))

    git!(root, [
      "mv",
      "openspec/changes/other-change",
      "openspec/changes/archive/2026-12-19-other-change"
    ])

    git!(root, ["commit", "-q", "-m", "archive other"])
    Lagrange.Loop.Store.LoopMove.settle(root)

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: @done}])

    assert [_] = ScriptedAgent.requests(script)
  end

  @tag scenario: "coding-loop/FR-10400/S2"
  test "a wait on a task ticked by its commit on the base runs at once", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 One"])},
        "other-change" => %{tasks: tasks(["1.1 Two"])}
      })

    git!(root, ["commit", "-q", "--allow-empty", "-m", "two\n\nChange: other-change\nTask: 1.1"])
    waited!(root, "c", "1.1", "after:other-change 1.1")

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: @done}])

    assert [_] = ScriptedAgent.requests(script)
  end
end
