defmodule Lagrange.Loop.WaitOnUnrunTaskTest do
  # protects: coding-loop/FR-10400 a task whose `after:` names an earlier open
  # task the run does not take (a person's) gets no turn; the next startable
  # task runs instead, or the run ends waiting.
  use Lagrange.Loop.Case, async: true

  @done %{"done" => "a", "fragile" => "nothing", "next" => "nothing"}
  @person "1.1 Approve the plan {person: owner}"

  @tag scenario: "coding-loop/FR-10400/S1"
  @tag subject: "coding-loop/FR-10400/S1/no-startable-task"
  test "the task after an open person task is skipped and the next one runs", %{dir: dir} do
    lines = [
      @person,
      "1.2 After 1.1 build `lib/a.ex`",
      "1.3 Build `lib/b.ex` {after: 1.2}",
      "1.4 Build `lib/c.ex`"
    ]

    root = repo!(dir, %{"c" => %{tasks: tasks(lines)}})

    {{:ok, _, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/c.ex" => "c"}, note: @done}])

    assert [_] = ScriptedAgent.requests(script)
    assert [%{task: "1.4", state: :converged}] = runs(loop)

    assert %{"1.2" => "waits on after:1.1" <> _, "1.3" => "waits on after:1.2" <> _} =
             Map.new(events(loop, "skipped"), &{&1.data["task"], &1.data["reason"]})
  end

  @tag scenario: "coding-loop/FR-10400/S1"
  @tag subject: "coding-loop/FR-10400/S1/an-open-person-task"
  test "with no startable task the run ends waiting and starts no coder", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks([@person, "1.2 Build `lib/a.ex` {after: 1.1}"])}})

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [])

    assert ScriptedAgent.requests(script) == []
    assert runs(loop) == []
    assert Enum.any?(events(loop, "skipped"), &(&1.data["task"] == "1.2"))
  end
end
