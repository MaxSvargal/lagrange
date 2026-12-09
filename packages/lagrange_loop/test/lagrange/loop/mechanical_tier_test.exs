defmodule Lagrange.Loop.MechanicalTierTest do
  # protects: coding-loop/FR-1952 - a task marked {tier: mechanical} launches on the mechanical entry and moves to the standard entry after two failed checks
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config

  @config ~s([models: [coder: "opus", fallback: "haiku", mechanical: "sonnet"]])

  defp models(script), do: Enum.map(ScriptedAgent.requests(script), & &1.model[:model])

  @tag scenario: "coding-loop/FR-1952/S1"
  test "a marked task launches on the mechanical setting, an unmarked one on the coder model",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One {tier: mechanical}", "1.2 Two"])}},
        config: @config
      )

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    assert models(script) == ["sonnet", "opus"]
    assert Config.tier(Config.load(root), :mechanical, :coupled)[:model] == "sonnet"
  end

  @tag scenario: "coding-loop/FR-1952/S2"
  test "two failed checks move the third turn of a marked task to the standard entry", %{dir: dir} do
    config =
      ~s([models: [coder: "opus", fallback: "haiku", mechanical: "sonnet", standard_reviewer: "haiku"], tiers: [standard: [model: "opus"]]])

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One {tier: mechanical}"])}}, config: config)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "RED 1"}},
        %{write: %{"lib/a.ex" => "RED 2"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    assert models(script) == ["sonnet", "sonnet", "opus"]

    assert [%{data: %{"model" => "opus", "from_model" => "sonnet"}}] =
             Enum.filter(events(loop, "repair"), &(&1.data["tier"] == "standard"))
  end

  @tag scenario: "coding-loop/FR-1952/S3"
  test "a marked task with no mechanical setting launches on haiku", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One {tier: mechanical}"])}})

    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert models(script) == ["haiku"]
  end
end
