defmodule Gatehouse.StepWarnsTest do
  @moduledoc "`verification/FR-1176` S1 to S6: a warning has an owner and an end."
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Step, Table, Warns}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @owned [change: "pay-x", until: ~D[2026-12-01]]

  defp warning(name, warns),
    do: %Step{name: name, run: fn _argv -> {:warned, "x"} end, fix: {:edit, "x"}, warns: warns}

  defp open!(root, change),
    do: File.mkdir_p!(Path.join([root, "openspec", "changes", change]))

  defp run(gate, steps, root, today), do: Gates.run(steps, Warns.option(gate, root, today))

  defp statuses(results), do: Enum.map(results, &{&1.step.name, &1.status})

  @tag scenario: "verification/FR-1176/S1"
  test "before the date the step warns naming its change and date, and the run passes",
       %{tmp_dir: root} do
    open!(root, "pay-x")

    for today <- [~D[2026-11-20], ~D[2026-12-01]] do
      results = run(:prepush, [warning("owned", @owned)], root, today)

      assert [%{status: :warned, message: message}] = results
      assert message =~ ~r/\Ax \(until 2026-12-01, pay-x\)\z/
      assert Gates.report("gate", results) == {:warned, "owned"}
    end
  end

  @tag scenario: "verification/FR-1176/S2"
  test "past the date the step fails naming the date, and the run fails", %{tmp_dir: root} do
    open!(root, "pay-x")
    results = run(:prepush, [warning("owned", @owned)], root, ~D[2026-12-02])

    assert [%{status: :failed, message: message}] = results
    assert message =~ "ended on 2026-12-01"
    assert message =~ "pay-x"
    assert_raise Mix.Error, fn -> Gates.report("gate", results) end
  end

  @tag scenario: "verification/FR-1176/S3"
  test "a warning with no owner fails the process gate", %{tmp_dir: root} do
    results = run(:openspec_check, [warning("ownerless", nil)], root, ~D[2026-11-20])

    assert [%{status: :failed, message: message}] = results
    assert message =~ "`ownerless`"
    assert message =~ "no change and no date"
  end

  @tag scenario: "verification/FR-1176/S4"
  test "the commit gate keeps both warnings and passes", %{tmp_dir: root} do
    open!(root, "pay-x")
    steps = [warning("owned", @owned), warning("ownerless", nil)]
    results = run(:precommit, steps, root, ~D[2026-12-02])

    assert statuses(results) == [{"owned", :warned}, {"ownerless", :warned}]
    assert hd(results).message =~ "(until 2026-12-01, pay-x)"
    assert Gates.report("gate", results) == {:warned, "owned, ownerless"}
    refute Warns.ends?(:precommit)
  end

  @tag scenario: "verification/FR-1176/S5"
  test "a change neither open nor archived fails naming it", %{tmp_dir: root} do
    results = run(:prepush, [warning("owned", @owned)], root, ~D[2026-11-20])

    assert [%{status: :failed, message: message}] = results
    assert message =~ "`pay-x`"
    assert message =~ "neither open nor archived"

    File.mkdir_p!(Path.join([root, "openspec", "changes", "archive", "2026-11-30-pay-x"]))
    assert [%{status: :warned}] = run(:prepush, [warning("owned", @owned)], root, ~D[2026-11-20])
  end

  @tag scenario: "verification/FR-1176/S6"
  test "a step keyed on the actor keeps a non-agent's warning in the push gate",
       %{tmp_dir: root} do
    step = %{warning("readonly", nil) | actor: true}

    for gate <- [:prepush, :openspec_check] do
      assert [%{status: :warned, message: "x"}] = run(gate, [step], root, ~D[2026-12-02])
    end

    assert [%{status: :failed}] = run(:prepush, [%{step | actor: false}], root, ~D[2026-12-02])
  end

  @tag scenario: "verification/FR-1176/S6"
  test "a standing report keeps its warning in the push gates, as deps.audit declares",
       %{tmp_dir: root} do
    step = warning("deps.audit", :report)

    for gate <- [:prepush, :openspec_check] do
      assert [%{status: :warned, message: "x"}] = run(gate, [step], root, ~D[2026-12-02])
    end

    assert Gatehouse.Steps.step(:"deps.audit").warns == :report
    assert Gatehouse.Steps.step(:complexity).warns == :report
    assert Table.warns(%{prepush: [step]}) == ""
  end

  @tag subject: "Gatehouse.Table.warns/1"
  test "the gate table prints each step's change and date" do
    text = Table.warns(%{prepush: [warning("owned", @owned), warning("ownerless", nil)]})

    assert text =~ "| prepush | `owned` | `pay-x` | 2026-12-01 |"
    refute text =~ "ownerless"
    assert Table.warns(%{prepush: [warning("ownerless", nil)]}) == ""
  end
end
