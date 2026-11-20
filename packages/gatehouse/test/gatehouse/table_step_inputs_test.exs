# protects: gates/FR-032 - a gate step that declares no input key cannot be added silently
defmodule Gatehouse.TableStepInputsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Step, Table}

  defp step(name, opts \\ []),
    do: struct!(Step, [name: name, fix: {:edit, "x"}, run: fn _ -> :ok end] ++ opts)

  defp check(steps, baseline), do: Table.check(%{precommit: steps}, step_inputs: baseline)

  @tag scenario: "gates/FR-032/S1"
  test "a new undeclared step fails, naming the step and the row to add" do
    assert {:error, [problem]} = check([step("compile"), step("fresh")], %{})
    assert problem =~ "`fresh`"
    assert problem =~ "fresh<TAB>owner<TAB>end date<TAB>reason"
  end

  @tag scenario: "gates/FR-032/S2"
  test "a baseline row holds the step, and compile and a suite need none" do
    steps = [step("compile"), step("fresh"), step("suite", suites: true)]
    assert :ok = check(steps, %{"fresh" => ["me", "2026-12-31", "later"]})
  end

  @tag scenario: "gates/FR-032/S3"
  test "a row for a step that now declares, or that is gone, fails" do
    row = %{"fresh" => ["me", "2026-12-31", "later"]}

    for declared <- [[paths: ["lib/**"]], [reads: [content: ["lib/**"]]], [tree: "all of it"]] do
      assert {:error, [problem]} = check([step("fresh", declared)], row)
      assert problem =~ "`fresh`" and problem =~ "remove the row"
    end

    assert {:error, [gone]} = check([step("other", paths: ["x"])], row)
    assert gone =~ "no such step"
  end

  @tag scenario: "gates/FR-032/S4"
  test "a blank whole-tree reason fails, and so does tree: beside paths:" do
    assert {:error, [problem]} = check([step("fresh", tree: "  ")], %{})
    assert problem =~ "`fresh`" and problem =~ "no reason"

    assert {:error, [both]} = check([step("fresh", tree: "why", paths: ["a"])], %{})
    assert both =~ "beside"
  end

  @tag scenario: "gates/FR-032/S5"
  test "a project with no baseline is not asked" do
    assert :ok = Table.check(%{precommit: [step("fresh"), step("blank", tree: "")]})
    assert :ok = check([step("fresh")], nil)
  end

  test "a baseline file is rows of step, owner, end date and reason" do
    rows = Table.rows("# note\nfresh\tme\t2026-12-31\tlater\n")
    assert rows == %{"fresh" => ["me", "2026-12-31", "later"]}
    assert_raise Mix.Error, ~r/needs an owner/, fn -> Table.rows("fresh\t\t2026-12-31\tx\n") end
  end
end
