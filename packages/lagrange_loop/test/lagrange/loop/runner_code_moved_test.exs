defmodule Lagrange.Loop.RunnerCodeMovedTest do
  # protects: coding-loop/FR-1916 a run whose loaded code differs from the installed
  # build ends with 75 after the task it is in, before the next one starts, and
  # records code_moved; a run on its last task or on the installed build goes on.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop

  defp loop_of(root), do: Enum.find(Ash.read!(Loop), &(&1.repo_root == root))

  @tag scenario: "coding-loop/FR-1916/S1"
  test "stale code ends the run with 75 after its first task", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    stale = fn -> [Lagrange.Loop.Runner] end

    assert catch_exit(
             run_loop(
               root,
               ["c"],
               [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
               stale: stale
             )
           ) == {:shutdown, 75}

    loop = loop_of(root)
    assert [%{data: %{"task" => "1.1", "count" => 1} = data}] = events(loop, "code_moved")
    assert data["modules"] == ["Lagrange.Loop.Runner"]
    assert Enum.map(events(loop, "task_started"), & &1.data["task"]) == ["1.1"]
  end

  @tag scenario: "coding-loop/FR-1916/S2"
  test "a run on the installed build or on its last task goes on", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    steps = [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], steps, stale: fn -> [] end)
    assert events(loop, "code_moved") == []

    other = Path.join(dir, "other")
    File.mkdir_p!(other)
    last = repo!(other, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, _} =
      run_loop(last, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        stale: fn -> [Lagrange.Loop.Runner] end
      )

    assert events(loop, "code_moved") == []
  end
end
