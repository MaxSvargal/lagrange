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

  defp gateway_unit(dir, extra \\ []) do
    dest = Path.join(dir, "ex-sandbox-gateway.service")

    {out, status} =
      System.cmd(@render, [@gateway, dest | @vars ++ extra],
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

  describe "sandbox/FR-339/S1" do
    @describetag scenario: "sandbox/FR-339/S1"

    @tag subject: "sandbox/FR-339/S1"
    test "the remote unit holds its own workspaces, the platform's binds nothing",
         %{tmp_dir: dir} do
      remote =
        gateway_unit(dir, [
          "lagrange_gateway_unit_user=acme-gw",
          "lagrange_gateway_unit_uid=997",
          "lagrange_gateway_unit_workspace=/var/lib/acme/tenants"
        ])

      assert values(remote, "User") == ["acme-gw"]
      assert values(remote, "BindPaths") == []
      assert values(remote, "RequiresMountsFor") == ["/var/lib/acme/tenants"]
      refute Enum.any?(remote, &(&1 =~ "-mounts")), "the remote unit names the NFS mount"
      refute Enum.any?(values(remote, "Environment"), &(&1 =~ "WORKSPACE_HANDOFF"))
      assert "XDG_RUNTIME_DIR=/run/user/997" in values(remote, "Environment")

      platform = gateway_unit(dir)
      assert values(platform, "User") == ["reelsberry"]
      assert values(platform, "BindPaths") == []
      assert values(platform, "RequiresMountsFor") == []
    end
  end

  describe "sandbox/FR-345/S1" do
    @describetag scenario: "sandbox/FR-345/S1"

    @tag subject: "sandbox/FR-345/S1"
    test "the remote gateway leaves the hand-off to the platform's, which keeps its own",
         %{tmp_dir: dir} do
      remote =
        gateway_unit(dir, [
          "lagrange_gateway_unit_user=acme-gw",
          "lagrange_gateway_unit_uid=997",
          "lagrange_gateway_unit_bind=/var/lib/acme-gw-mounts/tenants:/var/lib/acme/tenants"
        ])

      assert "EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere" in values(remote, "Environment")
      refute Enum.any?(values(gateway_unit(dir), "Environment"), &(&1 =~ "WORKSPACE_HANDOFF"))
    end
  end
end
