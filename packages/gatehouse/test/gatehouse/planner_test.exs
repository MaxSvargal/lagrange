defmodule Gatehouse.PlannerTest do
  use ExUnit.Case, async: true

  defmodule OnlyLib do
    @behaviour Gatehouse.Planner
    def plan(_scope, changed) do
      case Enum.filter(changed, &String.starts_with?(&1, "lib/")) do
        [] -> :skip
        paths -> {:run, paths}
      end
    end
  end

  test "the configured planner decides; the default runs every step whole" do
    assert Gatehouse.Planner.function([]).("format", []) == {:run, []}
    planner = Gatehouse.Planner.function(planner: OnlyLib)
    assert planner.("format", ["README.md"]) == :skip
    assert planner.("format", ["lib/a.ex"]) == {:run, ["lib/a.ex"]}
  end
end
