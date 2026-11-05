defmodule Lagrange.Loop.ModelsTest do
  # protects: the product pins each role's model per blast radius, the
  # loop refuses an override or a checker on the model it checks, and
  # every turn is a run event with its usage.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Config, Log}

  @tag scenario: "coding-loop/FR-022/S1"
  test "a --model the settings do not name is refused", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], model: "gpt-x")

    assert reason =~ "--model gpt-x"
    assert reason =~ "loop: [models:]"
    assert ScriptedAgent.requests(script) == []
  end

  @tag scenario: "coding-loop/FR-022/S2"
  test "log shows each turn's role, radius, model, usage, peak, cost, wall time and tools",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"]), radius: "contained"}},
        config: ~s([models: [coder: [model: "opus", effort: "high"], fallback: "sonnet"]])
      )

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [1000, 3000], output: 50, cost: 0.25}
      ])

    {:ok, log} = Log.text(root, String.slice(loop.id, 0, 8))
    [turn] = String.split(log, "\n") |> Enum.filter(&(&1 =~ " turn c "))

    for part <-
          ~w(role=coder radius=contained model=opus effort=high input=4000 cache_creation=0
             cache_read=0 output=100 peak=3000 cost_usd=0.25 wall_ms=5 tool_calls=2) do
      assert turn =~ part
    end
  end

  @tag scenario: "coding-loop/FR-022/S3"
  test "each change's coder runs on the model of its blast radius", %{dir: dir} do
    config =
      ~s([models: [coder: [contained: "m1", coupled: "m2", critical: "m2"], fallback: "m3"]])

    changes = %{
      "c" => %{tasks: tasks(["1.1 One"]), radius: "contained"},
      "d" => %{tasks: tasks(["1.1 One"]), radius: "critical"}
    }

    root = repo!(dir, changes, config: config)

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c", "d"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    assert Enum.map(ScriptedAgent.requests(script), & &1.model[:model]) == ["m1", "m2"]
    loaded = Config.load(root)
    assert Config.model(loaded, :reviewer, :contained)[:model] == "m3"
    assert Config.model(loaded, :reviewer, :critical)[:model] == "m3"
  end

  @tag scenario: "coding-loop/FR-022/S4"
  test "a reviewer on the coder's model for one radius refuses the start", %{dir: dir} do
    config = """
    [models: [coder: [contained: "m1", coupled: "m2", critical: "m2"],
              reviewer: [contained: "m2", coupled: "m2", critical: "m3"],
              fallback: "m3"]]
    """

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    {{:refused, [reason]}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    assert reason =~ "reviewer:"
    assert reason =~ "coupled"
    assert ScriptedAgent.requests(script) == []
  end
end
