defmodule Lagrange.Loop.SessionBudgetTest do
  # protects: a session's budget is its peak context per call, config load
  # refuses a budget a model cannot hold, the session rotates at a task
  # boundary when peak plus estimate passes the soft share, and every prompt states the budget left.
  use Lagrange.Loop.Case, async: true

  @tag scenario: "coding-loop/FR-052/S1"
  test "a task whose estimate does not fit under the peak starts a new session", %{dir: dir} do
    body = tasks(["1.1 One", "1.2 Two", "1.3 Three {tokens: 50000}"])

    root =
      repo!(dir, %{"c" => %{tasks: body}}, config: "[session_tokens: 220_000, soft_share: 0.8]")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [60_000, 100_000]},
        %{write: %{"lib/b.ex" => "b"}, calls: [150_000, 180_000]},
        %{write: %{"lib/c.ex" => "c"}}
      ])

    [one, two, three] = Enum.map(ScriptedAgent.requests(script), & &1.session)
    assert one == two
    refute three == two
    [rotated] = events(loop, "rotated")
    assert rotated.data["reason"] =~ "peak 180000 plus the estimate 50000"
    assert Enum.map(events(loop, "closed"), & &1.data["peak"]) == [100_000, 180_000, 1000]
  end

  @tag scenario: "coding-loop/FR-052/S2"
  test "a budget above a model's window less its output reserve refuses the start", %{dir: dir} do
    config = """
    [session_tokens: 220_000,
     models: [coder: [model: "small", window: 200_000, max_output: 32_000], fallback: "sonnet"]]
    """

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    {{:refused, [reason]}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert reason =~ "session_tokens"
    assert reason =~ "small"
    assert reason =~ "220000 > 168000"
    assert ScriptedAgent.requests(script) == []
  end

  @tag scenario: "coding-loop/FR-052/S3"
  test "the next task's prompt states the budget and what is left", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two {tokens: 30000}"])}},
        config: "[session_tokens: 220_000]"
      )

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [40_000, 90_000]},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert first.prompt =~ "session_tokens 220000, soft share at 121000, 220000 left"
    assert second.prompt =~ "session_tokens 220000, soft share at 121000, 130000 left"
  end
end
