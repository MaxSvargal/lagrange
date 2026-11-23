defmodule Lagrange.Hosting.Beam.WorkspaceReclaimTest do
  @moduledoc """
  Before a remote start the platform runs the gateway role's root helper on the
  sandbox's workspace through `sudo -n`, and a host without the helper starts the
  sandbox as before (`sandbox/FR-342`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Beam.WorkspaceReclaim

  @tag scenario: "sandbox/FR-342/S1"
  test "the helper runs without a password prompt on the workspace path" do
    assert WorkspaceReclaim.command("/var/lib/axonn/tenants/t/workspaces/w") ==
             {"sudo",
              [
                "-n",
                "/usr/local/sbin/lagrange-workspace-reclaim",
                "/var/lib/axonn/tenants/t/workspaces/w"
              ]}
  end

  @tag scenario: "sandbox/FR-342/S2"
  test "a sandbox without a workspace or a host without the helper starts as before" do
    assert WorkspaceReclaim.before_launch(%{id: Ash.UUID.generate(), workspace_path: nil}) == :ok

    assert WorkspaceReclaim.before_launch(%{
             id: Ash.UUID.generate(),
             workspace_path: "/nonexistent/workspaces/w"
           }) == :ok
  end
end
