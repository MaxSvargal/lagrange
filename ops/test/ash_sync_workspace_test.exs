defmodule Ops.AshSyncWorkspaceTest do
  # protects: verification/FR-1069, the workspace's own Ash domains match
  # their sidecars, and openspec.check runs the check.
  use ExUnit.Case, async: true

  @tag scenario: "verification/FR-1069/S3"
  @tag timeout: 600_000
  test "ash_sync --check passes in the Lagrange workspace, and openspec.check lists it" do
    assert Enum.any?(Ops.Gates.list(:openspec_check), &(&1.name == "ash sync"))

    {output, status} =
      System.cmd("mix", ["gatehouse.openspec.ash_sync", "--check"],
        cd: Ops.Gates.root(),
        env: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "dev"}]),
        stderr_to_stdout: true
      )

    assert status == 0, output
  end
end
