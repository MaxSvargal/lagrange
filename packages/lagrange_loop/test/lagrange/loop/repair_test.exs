defmodule Lagrange.Loop.RepairTest do
  # protects: a failed check resumes the coder's own session up to
  # `repairs`, then one restart in a new session on the fallback model with
  # a failure summary, then a park that lets the next task run.
  use Lagrange.Loop.Case, async: false

  defp red(n), do: %{write: %{"lib/r#{n}.ex" => "RED"}, delete: ["lib/r#{n - 1}.ex"]}

  @tag scenario: "coding-loop/FR-004/S1"
  test "a repair runs in the coder's session", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "a"}}])

    [first, repair] = ScriptedAgent.requests(script)
    assert first.resume == nil
    assert repair.resume == first.session
    assert repair.session == first.session
    assert [%{data: %{"round" => 1}}] = events(loop, "repair")
  end

  @tag scenario: "coding-loop/FR-004/S2"
  test "with every repair and the restart spent the task waits and the next one runs",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    steps = [
      red(1),
      red(2),
      red(3),
      red(4),
      %{write: %{"lib/b.ex" => "b"}, delete: ["lib/r4.ex"]}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)

    assert ScriptedAgent.left(script) == []
    assert Enum.map(runs(loop), &{&1.task, &1.state}) == [{"1.1", :waiting}, {"1.2", :converged}]
    [one, _two] = runs(loop)
    assert one.ask =~ "after 2 repairs and the restart"
    assert one.ref =~ "refs/loop/"
  end

  @tag scenario: "coding-loop/FR-004/S3"
  test "the restart is a new session on the fallback model with the failure summary only",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    steps = [
      red(1),
      red(2),
      red(3),
      %{write: %{"lib/a.ex" => "a"}, delete: ["lib/r3.ex"]},
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)
    [first, r1, r2, restart, next] = ScriptedAgent.requests(script)

    assert r1.session == first.session and r2.session == first.session
    assert restart.resume == nil
    refute restart.session == first.session
    assert restart.model[:model] == "sonnet"
    assert restart.prompt =~ "## Failure summary"
    assert restart.prompt =~ "lib/r3.ex"
    refute restart.prompt =~ "Your last answer"
    refute restart.prompt =~ "lib/r1.ex"
    assert restart.system == first.system

    assert next.resume == nil
    refute next.session in [first.session, restart.session]
    assert next.model[:model] == "opus"

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert subjects(root, branch) == ["c: task 1.1", "c: task 1.2"]
  end
end
