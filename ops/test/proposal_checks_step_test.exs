defmodule Ops.ProposalChecksStepTest do
  # protects: verification/FR-1305
  use ExUnit.Case, async: true

  defp step, do: Enum.find(Ops.Gates.list(:precommit), &(&1.name == "proposal_checks"))

  defp plan(paths),
    do: Gatehouse.Planner.plan(step(), paths, &Ops.DiffScope.plan(&1, &2, fn _ -> {:ok, ""} end))

  @tag scenario: "verification/FR-1305/S1"
  test "a changed design or proposal runs the step" do
    assert step() != nil
    refute plan(["openspec/changes/x/design.md"]) == :skip
    refute plan(["openspec/changes/x/proposal.md"]) == :skip
  end

  @tag scenario: "verification/FR-1305/S2"
  test "a source-only diff skips the step" do
    assert plan(["packages/gatehouse/lib/gatehouse.ex", "openspec/changes/x/tasks.md"]) == :skip
  end
end
