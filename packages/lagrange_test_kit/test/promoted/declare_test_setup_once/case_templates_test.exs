defmodule Lagrange.Promoted.DeclareTestSetupOnce.CaseTemplatesTest do
  @moduledoc """
  Promoted out of the archived change declare-test-setup-once.

  `testing/FR-069/S1` -- a conn-case module holds its declared claim.
  """
  use KitTest.ConnCase, async: true

  @moduletag shares: [kit_port: :exclusive]

  describe "a conn-case module's share claim" do
    @describetag scenario: "testing/FR-069/S1"

    test "no unit of the claimed resource is free while the conn-case module runs", %{conn: conn} do
      assert LagrangeTestKit.Shares.free()[:kit_port] == 0
      assert %Plug.Conn{} = conn
    end
  end
end
