defmodule Lagrange.Promoted.DeclareTestSetupOnce.AdminCaseTemplateTest do
  @moduledoc """
  Promoted out of the archived change declare-test-setup-once.

  `testing/FR-069/S2` -- an admin conn-case module holds its declared claim.
  """
  use LagrangeAdminKit.ConnCase, async: true

  @moduletag shares: [admin_port: :exclusive]

  describe "an admin module's share claim" do
    @describetag scenario: "testing/FR-069/S2"

    test "no unit of the claimed resource is free while the admin module runs", %{conn: conn} do
      assert LagrangeTestKit.Shares.free()[:admin_port] == 0
      assert %Plug.Conn{} = conn
    end
  end
end
