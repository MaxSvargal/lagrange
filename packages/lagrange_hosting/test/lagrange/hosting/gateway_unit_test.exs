defmodule Lagrange.Hosting.GatewayUnitTest do
  @moduledoc "`deployment/FR-091` S3 and S4: what the rendered gateway unit holds and runs under."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @gateway Path.expand(
             "../../../priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2",
             __DIR__
           )
  @slot Path.join(LagrangeHost.package_roles(), "platform/templates/product@.service.j2")
  @vars [
    "lagrange_product=reelsberry",
    "lagrange_uid=1001",
    "lagrange_gateway_root=/opt/reelsberry/gateway"
  ]

  defp gateway_unit(dir) do
    dest = Path.join(dir, "ex-sandbox-gateway.service")

    {out, status} =
      System.cmd(@render, [@gateway, dest | @vars],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    dest |> File.read!() |> String.split("\n", trim: true)
  end

  defp values(lines, key) do
    for line <- lines, [^key, value] <- [String.split(line, "=", parts: 2)], do: value
  end

  defp wrapper(exec_start), do: exec_start |> String.split(" -- ") |> hd()

  describe "deployment/FR-091/S3" do
    @describetag scenario: "deployment/FR-091/S3"

    @tag subject: "deployment/FR-091/S3"
    test "the gateway unit loads no env file or credential and sets no secret", %{tmp_dir: dir} do
      unit = gateway_unit(dir)

      for key <- ~w(EnvironmentFile LoadCredential LoadCredentialEncrypted SetCredential
                    SetCredentialEncrypted ImportCredential PassEnvironment),
          do: assert(values(unit, key) == [], "the gateway unit sets #{key}")

      secret = ~r/SECRET|KEY|TOKEN|PASSWORD|PASSWD|COOKIE|DATABASE|DB_|CREDENTIAL/i

      for value <- values(unit, "Environment"),
          do: refute(value =~ secret, "the gateway unit sets #{value}")

      refute Enum.any?(unit, &(&1 =~ "/etc/reelsberry")),
             "the gateway unit names the platform's configuration directory"
    end
  end

  describe "deployment/FR-091/S4" do
    @describetag scenario: "deployment/FR-091/S4"

    @tag subject: "deployment/FR-091/S4"
    test "the gateway grants no capability and runs under the platform release's wrapper",
         %{tmp_dir: dir} do
      unit = gateway_unit(dir)

      for key <- ~w(AmbientCapabilities CapabilityBoundingSet),
          value <- values(unit, key),
          do: assert(String.trim(value) in ["", "~"], "the gateway unit sets #{key}=#{value}")

      refute "root" in values(unit, "User")
      assert [exec_start] = values(unit, "ExecStart")
      refute String.starts_with?(exec_start, ["+", "!", "@"])

      [slot_exec_start] = @slot |> File.read!() |> String.split("\n") |> values("ExecStart")
      assert wrapper(exec_start) == wrapper(slot_exec_start)
      assert wrapper(exec_start) =~ "unshare --user"
    end
  end
end
