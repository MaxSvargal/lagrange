defmodule Ops.ProposedContractStepTest do
  # protects: verification/FR-1046
  use ExUnit.Case, async: true

  defp step, do: Enum.find(Ops.Gates.list(:precommit), &(&1.name == "proposed_contract"))

  defp plan(paths),
    do: Gatehouse.Planner.plan(step(), paths, &Ops.DiffScope.plan(&1, &2, fn _ -> {:ok, ""} end))

  test "precommit runs the proposed_contract step with a fix, and prepush leaves it to openspec.check" do
    assert %Gatehouse.Step{fix: {:edit, _}} = step()
    refute Enum.any?(Ops.Gates.list(:prepush), &(&1.name == "proposed_contract"))
  end

  test "a changed proposed contract, spec delta or tasks.md runs the step; a source-only diff skips it" do
    refute plan(["openspec/changes/x/proposed/contract.yaml"]) == :skip
    refute plan(["openspec/changes/x/specs/verification/spec.md"]) == :skip
    refute plan(["openspec/changes/x/tasks.md"]) == :skip
    assert plan(["packages/gatehouse/lib/gatehouse.ex"]) == :skip
  end
end
