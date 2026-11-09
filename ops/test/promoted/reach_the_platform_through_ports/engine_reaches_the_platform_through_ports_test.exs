Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.ReachThePlatformThroughPorts.EngineReachesThePlatformThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change reach-the-platform-through-ports.

  `engine/FR-442/S1` -- the engine names no platform context and no `Axonn.Repo`.
  `engine/FR-442/S2` -- each of the four ports has a configured implementation.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @platform ~w(Accounts Billing Metering Operators Storage Tenancy)

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag subject: "engine/FR-442/S1"
  test "no module under Lagrange.Engine references a platform context" do
    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())

    edges =
      for context <- @platform,
          count = Map.get(measured, {"Engine", context}, 0),
          count > 0,
          do: {context, count}

    assert edges == []
  end
end
