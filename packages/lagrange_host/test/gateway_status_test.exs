defmodule LagrangeHost.GatewayStatusTest do
  @moduledoc "`deployment/FR-219`: the status reader and the probe name the gateway and a missing reader."
  # Sync: cwd -- host.status and host.probe read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")
  @gateway "ex-sandbox-gateway.service"
  @missing "sudo: /usr/local/bin/lagrange-status: command not found\n"

  @inventory """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    root = Path.join(dir, "product")
    File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
    File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), @inventory)
    {:ok, bin: bin, root: root}
  end

  defp gateway_unit(ctx, state) do
    path = Path.join(ctx.bin, "systemctl")

    File.write!(path, """
    #!/bin/sh
    printf 'LoadState=loaded\\nActiveState=#{state}\\nSubState=#{state}\\nNRestarts=4\\n'
    """)

    File.chmod!(path, 0o755)
  end

  defp reader(ctx, args) do
    System.cmd("python3", ["-I", @script | args],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_GATEWAY_UNIT", @gateway}
      ],
      stderr_to_stdout: true
    )
  end

  defp items(out), do: out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp task(ctx, module, runner) do
    Mix.Task.reenable(Mix.Task.task_name(module))

    capture_io(fn ->
      error =
        assert_raise Mix.Error, fn ->
          File.cd!(ctx.root, fn -> module.run(["--json"], runner: runner) end)
        end

      send(self(), {:raised, error.message})
    end)
  end

  describe "deployment/FR-219/S1" do
    @describetag scenario: "deployment/FR-219/S1"

    @tag subject: "deployment/FR-219/S1"
    test "the reader's gateway verb names the unit's state and fails when it is down", ctx do
      gateway_unit(ctx, "active")

      assert {"ok gateway #{@gateway} active (active), 4 restarts\n", 0} ==
               reader(ctx, ["gateway"])

      gateway_unit(ctx, "failed")
      assert {out, 1} = reader(ctx, ["gateway"])
      assert out == "fail gateway #{@gateway} failed (failed), 4 restarts; no sandbox starts\n"
    end

    @tag subject: "deployment/FR-219/S1"
    test "host.status prints the gateway's state and sends the operator to its logs", ctx do
      line = "fail gateway #{@gateway} failed (failed), 4 restarts; no sandbox starts\n"
      out = task(ctx, Mix.Tasks.Host.Status, fn "ssh", _args, _opts -> {line, 1} end)

      assert [%{"item" => "gateway", "status" => "fail"} = gateway] = items(out)
      assert gateway["detail"] =~ "#{@gateway} failed (failed)"
      assert_received {:raised, message}
      assert message =~ "next: mix host.logs #{@gateway}"
    end
  end

  describe "deployment/FR-219/S2" do
    @describetag scenario: "deployment/FR-219/S2"

    @tag subject: "deployment/FR-219/S2"
    test "host.status names a missing lagrange-status and the converge that installs it", ctx do
      out = task(ctx, Mix.Tasks.Host.Status, fn "ssh", _args, _opts -> {@missing, 1} end)

      assert [missing] = items(out)
      assert missing["item"] == "lagrange-status"
      assert missing["detail"] == "/usr/local/bin/lagrange-status is not on the host"
      assert_received {:raised, message}
      assert message =~ "next: mix host.converge"
    end

    @tag subject: "deployment/FR-219/S2"
    test "a guest's host.status names the guest's own missing reader", ctx do
      reader = "/usr/local/bin/shop-status"

      File.write!(
        Path.join(ctx.root, "ops/host.exs"),
        inspect(%{release: "shop", status: reader})
      )

      answer = "sudo: #{reader}: command not found\n"
      out = task(ctx, Mix.Tasks.Host.Status, fn "ssh", _args, _opts -> {answer, 1} end)

      assert [missing] = items(out)
      assert missing["item"] == "shop-status"
      assert missing["detail"] == "#{reader} is not on the host"
    end
  end

  describe "deployment/FR-219/S3" do
    @describetag scenario: "deployment/FR-219/S3"

    @tag subject: "deployment/FR-219/S3"
    test "host.probe reports the gateway, and names a missing lagrange-status", ctx do
      down = "fail gateway #{@gateway} inactive (dead), 0 restarts; no sandbox starts\n"

      probe = fn answer ->
        fn "ssh", [_target, command], _opts ->
          if command =~ "lagrange-status gateway", do: answer, else: {"", 0}
        end
      end

      out = task(ctx, Mix.Tasks.Host.Probe, probe.({down, 1}))
      assert [%{"item" => "sandbox-launch"}, gateway] = items(out)
      assert gateway["status"] == "fail" and gateway["detail"] =~ "inactive (dead)"

      out = task(ctx, Mix.Tasks.Host.Probe, probe.({@missing, 1}))
      assert [%{"item" => "sandbox-launch"}, missing] = items(out)
      assert missing["item"] == "lagrange-status"
      assert missing["detail"] =~ "is not on the host"
    end
  end
end
