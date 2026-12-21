# guards: a task the merged base already closes starts no coder session; the loop records the skip with the closing commit as evidence
defmodule Lagrange.Loop.DoneOnBaseTest do
  use Lagrange.Loop.Case, async: true

  @tasks "openspec/changes/c/tasks.md"

  # The recorded shape: a lane lands task 1.3 on main, ticked, with its
  # `Change:` and `Task:` trailers, while the loop works on 1.1.
  defp land_task!(root) do
    body = root |> Path.join(@tasks) |> File.read!() |> String.replace("- [ ] 1.3", "- [x] 1.3")
    write!(root, @tasks, body)
    write!(root, "lib/c.ex", "done by a lane")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c: task 1.3\n\nChange: c\nTask: 1.3"])
    git!(root, ["rev-parse", "HEAD"])
  end

  test "a task a lane closed on main while the loop ran gets no session", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{
          tasks: tasks(["1.1 Build `lib/a.ex`", "1.2 Then `lib/b.ex`", "1.3 Last `lib/c.ex`"])
        }
      })

    test = self()

    steps = [
      %{write: %{"lib/a.ex" => "a"}, run: fn _ -> send(test, {:landed, land_task!(root)}) end},
      %{write: %{"lib/b.ex" => "b"}},
      %{write: %{"lib/c.ex" => "a second time"}}
    ]

    {{:ok, _outcome, loop}, script} = run_loop(root, ["c"], steps)
    assert_received {:landed, landed}

    assert length(ScriptedAgent.requests(script)) == 2

    assert [%{data: %{"task" => "1.3", "reason" => "done on the base", "evidence" => evidence}}] =
             events(loop, "skipped")

    assert evidence =~ String.slice(landed, 0, 10)
    assert Enum.map(events(loop, "task_started"), & &1.data["task"]) == ["1.1", "1.2"]
  end
end
