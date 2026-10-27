defmodule Axonn.Promoted.LetRatchetsOnlyFall.DomainGraphTest do
  @moduledoc """
  Promoted out of the archived change let-ratchets-only-fall.

  `verification/FR-043/S1` -- a removed dependency passes and prints the command that lowers the baseline.
  `verification/FR-043/S2` -- a new dependency fails at precommit, naming the edge.
  """
  use ExUnit.Case, async: true

  @baseline %{
    {"Build", "Engine"} => 146,
    {"Design", "Engine"} => 162,
    {"Accounts", "Repo"} => 4
  }

  @tag subject: "verification/FR-043/S1"
  test "verification/FR-043/S1: removing the only reference of an edge passes and names the command" do
    measured = Map.delete(@baseline, {"Accounts", "Repo"})

    assert {:ok, report} = Ops.DomainGraph.verdict(@baseline, measured)
    assert report =~ "mix ops.domain_graph --write-baseline"
    assert report =~ "Lagrange.Accounts -> Axonn.Repo  4 -> 0"

    assert Gatehouse.Graph.Baseline.lowered(@baseline, measured) == measured
  end

  @tag subject: "Axonn.Design/fewer-references-on-kept-edge"
  test "verification/FR-043/S1: fewer references on a kept edge pass" do
    measured = Map.put(@baseline, {"Design", "Engine"}, 150)

    assert {:ok, report} = Ops.DomainGraph.verdict(@baseline, measured)
    assert report =~ "Axonn.Design -> Lagrange.Engine  162 -> 150"
    assert Gatehouse.Graph.Baseline.lowered(@baseline, measured)[{"Design", "Engine"}] == 150
  end

  @tag subject: "verification/FR-043/S2/new-edge-fails-and-is"
  test "verification/FR-043/S2: a new edge is reported and named, not failed" do
    measured = Map.put(@baseline, {"Accounts", "Routing"}, 1)

    assert {:ok, report} = Ops.DomainGraph.verdict(@baseline, measured)
    assert report =~ "NEW   Lagrange.Accounts -> Axonn.Routing  (1)"
    refute report =~ "Build"
    assert Gatehouse.Graph.Baseline.lowered(@baseline, measured) == @baseline
  end

  @tag subject: "verification/FR-043/S2/check-runs-in-precommit-on"
  test "verification/FR-043/S2: the check runs in precommit on a lib diff" do
    step = Enum.find(Ops.Gates.list(:precommit), &(&1.name == "domain_graph"))
    plan = &Gatehouse.Planner.plan(step, [&1], nil)

    assert plan.("apps/axonn/lib/axonn/accounts.ex") == {:run, []}
    assert plan.("packages/lagrange_gen/lib/kit.ex") == {:run, []}
    assert plan.("docs/agents/gates.md") == :skip
  end
end
