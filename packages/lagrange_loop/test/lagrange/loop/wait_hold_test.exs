defmodule Lagrange.Loop.WaitHoldTest do
  # protects: coding-loop/FR-1984 a task wait holds only the later tasks that
  # name the waited or blocked task or follow the blocked one in its group.
  use Lagrange.Loop.Case, async: true

  @tag scenario: "coding-loop/FR-1984/S1"
  test "an independent task runs while the blocked one's group waits", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{
          tasks: tasks(["2.1 {person: machine} Sign in", "2.2 Use it", "2.3 More", "3.1 Other"])
        }
      })

    wait = %{
      "done" => "nothing",
      "fragile" => "nothing",
      "next" => "wait",
      "blocked" => %{
        "kind" => "waits_on_task",
        "on" => "2.1",
        "evidence" => "git -C W log --grep 'Task: 2.1': nothing"
      }
    }

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{note: wait}, %{write: %{"lib/other.ex" => "3.1"}}])

    assert for(e <- events(loop, "held"), do: e.data["task"]) == ["2.3"]
    assert [_blocked, other] = ScriptedAgent.requests(script)
    assert other.prompt =~ "3.1"
  end
end
