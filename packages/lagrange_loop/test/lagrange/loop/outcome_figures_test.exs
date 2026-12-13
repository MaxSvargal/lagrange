defmodule Lagrange.Loop.OutcomeFiguresTest do
  # protects: a closed task's loop_outcome record carries its estimate, size, stream and level (coding-loop/FR-938)
  use Lagrange.Loop.Case, async: true

  defp outcome(root) do
    [event] =
      for %{"kind" => "loop_outcome", "data" => %{"scope" => "task"} = data} <-
            Gatehouse.Events.read(root, with_test: true),
          do: data

    event
  end

  @tag scenario: "coding-loop/FR-938/S1"
  test "the outcome names estimate and size", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{
          tasks: tasks(["1.1 One {tokens: 30000}"]),
          meta: "stream: gates\nlevel: process\n"
        }
      })

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, calls: [20_000, 41_000]}])

    [closed] = events(loop, "closed")
    data = outcome(root)

    assert data["estimate"] == 30_000
    assert data["size"] == closed.data["size"]
    assert is_integer(data["size"]) and data["size"] > 0
    assert data["stream"] == "gates"
    assert data["level"] == "process"
  end

  @tag scenario: "coding-loop/FR-938/S2"
  test "a task with no estimate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, calls: [5_000, 12_000]}])

    data = outcome(root)

    assert data["estimate"] == nil
    assert is_integer(data["size"]) and data["size"] > 0
  end
end
