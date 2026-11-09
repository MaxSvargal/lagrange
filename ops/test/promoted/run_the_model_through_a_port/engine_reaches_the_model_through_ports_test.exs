defmodule Axonn.Promoted.RunTheModelThroughAPort.EngineReachesTheModelThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change run-the-model-through-a-port.

  `engine/FR-441/S1` -- the engine names no `Lagrange.ModelAccess` module.
  `engine/FR-441/S2` -- the configured adapters implement the two ports.
  `engine/FR-441/S3` -- an invocation runs on the fake harness with no OS process.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag subject: "engine/FR-441/no-module-under-axonn-engine"
  test "no module under Lagrange.Engine references ModelAccess" do
    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())
    assert Map.get(measured, {"Engine", "ModelAccess"}, 0) == 0
  end
end
