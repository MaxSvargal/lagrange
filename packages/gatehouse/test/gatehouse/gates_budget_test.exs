defmodule Gatehouse.GatesBudgetTest do
  @moduledoc "`gates/FR-027`: a step or a run over its time budget warns and keeps its status."
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Step}

  defp step(name, wait_ms, opts \\ []) do
    run = fn _argv ->
      receive do
      after
        wait_ms -> :ok
      end
    end

    Map.merge(%Step{name: name, run: run, fix: {:edit, "x"}}, Map.new(opts))
  end

  defp budget_lines do
    for {:mix_shell, :info, [line]} <- drain(), line =~ "budget:", do: line
  end

  defp drain do
    receive do
      message -> [message | drain()]
    after
      0 -> []
    end
  end

  @tag scenario: "gates/FR-027/S1"
  test "a slow step warns and keeps its status" do
    [result] = Gates.run([step("slow", 150, budget_s: 0.05)])

    assert result.status == :ok
    assert [line] = budget_lines()
    assert line =~ ~r/budget: slow took \d+\.\d+ s, over its 0\.05 s budget/
  end

  @tag scenario: "gates/FR-027/S2"
  test "a step within its budget, or with none, is silent" do
    results = Gates.run([step("quick", 0, budget_s: 5), step("unbudgeted", 150)])

    assert Enum.map(results, & &1.status) == [:ok, :ok]
    assert budget_lines() == []
  end

  @tag scenario: "gates/FR-027/S3"
  test "a run over its total budget says so, its steps do not" do
    results = Gates.run([step("one", 80), step("two", 80)], budget_s: 0.1, gate: "openspec.check")

    assert Enum.map(results, & &1.status) == [:ok, :ok]
    assert [line] = budget_lines()
    assert line =~ ~r/budget: openspec\.check took \d+\.\d+ s, over its 0\.1 s budget/
  end
end
