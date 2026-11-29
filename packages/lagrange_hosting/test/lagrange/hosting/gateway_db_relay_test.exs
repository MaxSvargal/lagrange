defmodule Lagrange.Hosting.GatewayDbRelayTest do
  @moduledoc "`sandbox/FR-340`: the remote gateway's relay to the platform's pooler."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @relay Path.expand("../../../priv/ansible/roles/gateway/templates/db-relay.service.j2", __DIR__)

  defp values(lines, key) do
    for line <- lines, [^key, value] <- [String.split(line, "=", parts: 2)], do: value
  end

  describe "sandbox/FR-340/S1" do
    @describetag scenario: "sandbox/FR-340/S1"

    @tag subject: "sandbox/FR-340/S1"
    test "the relay listens at the platform's socket path and forwards over the link",
         %{tmp_dir: dir} do
      dest = Path.join(dir, "acme-db-relay.service")

      vars = [
        "lagrange_product=acme",
        "lagrange_gateway_account=acme-gw",
        "lagrange_gateway_link_interface=wg0",
        "lagrange_gateway_db_socket_dir=/run/acme-db",
        "lagrange_gateway_db_port=6432",
        "lagrange_gateway_db_upstream=10.77.0.1"
      ]

      {out, status} =
        System.cmd(@render, [@relay, dest | vars],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      unit = dest |> File.read!() |> String.split("\n", trim: true)

      assert [exec_start] = values(unit, "ExecStart")
      assert exec_start =~ "UNIX-LISTEN:/run/acme-db/.s.PGSQL.6432,"
      assert exec_start =~ ~r/ TCP:10\.77\.0\.1:6432$/
      assert values(unit, "RuntimeDirectory") == ["acme-db"]
      assert values(unit, "RuntimeDirectoryPreserve") == ["yes"]
      assert values(unit, "User") == ["acme-gw"]
      assert values(unit, "DynamicUser") == []
    end
  end
end
