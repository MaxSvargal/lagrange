defmodule LagrangeHost.SandboxCapacityStatusTest do
  @moduledoc "`deployment/FR-429`: the status names an over-reserved gateway and long waits."
  # Sync: cwd -- host.status and host.probe read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")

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

  defp items(out), do: out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp tool(ctx, body) do
    path = Path.join(ctx.bin, "product-sandbox-launch")
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp reading(ctx, lines) do
    tool(ctx, """
    test "$1" = capacity || exit 2
    printf '#{Enum.join(lines, "\\n")}\\n'
    """)
  end

  defp reader(ctx, args) do
    System.cmd("python3", ["-I", @script | args],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_PRODUCT", "product"}
      ],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-429/S1" do
    @describetag scenario: "deployment/FR-429/S1"

    test "an over-reserved available gateway fails naming both amounts", ctx do
      reading(ctx, [
        "gateway\\tgw-1\\tavailable\\t4600\\t9216",
        "waiting\\t33\\t120\\t900"
      ])

      assert {out, 1} = reader(ctx, ["capacity"])
      assert out =~ ~r/^fail sandbox-capacity gw-1 reserves 9216 MB of 4600 MB/
    end

    test "host.status reports the item with the release's logs as its next step", ctx do
      line = "fail sandbox-capacity gw-1 reserves 9216 MB of 4600 MB; no start fits there\n"
      out = task(ctx, Mix.Tasks.Host.Status, fn "ssh", _args, _opts -> {line, 1} end)

      assert [%{"item" => "sandbox-capacity", "status" => "fail"} = item] = items(out)
      assert item["detail"] =~ "9216 MB of 4600 MB"
      assert item["next"] =~ "mix host.logs demo@"
      assert_received {:raised, message}
      assert message =~ "next: mix host.logs demo@"
    end

    test "host.probe reports the item", ctx do
      line = "fail sandbox-capacity gw-1 reserves 9216 MB of 4600 MB; no start fits there\n"

      runner = fn "ssh", [_target, command], _opts ->
        if command =~ "lagrange-status capacity", do: {line, 1}, else: {"", 0}
      end

      out = task(ctx, Mix.Tasks.Host.Probe, runner)

      assert [%{"item" => "sandbox-launch"}, %{"item" => "sandbox-capacity"} = item] = items(out)
      assert item["status"] == "fail" and item["next"] =~ "mix host.logs"
    end

    test "a gateway within its total is ok and names the free memory", ctx do
      reading(ctx, ["gateway\\tgw-1\\tavailable\\t4600\\t4060", "waiting\\t0\\t-\\t900"])

      assert {"ok sandbox-capacity 540 MB free on 1 available gateways, 0 starts waiting\n", 0} =
               reader(ctx, ["capacity"])
    end
  end

  describe "deployment/FR-429/S2" do
    @describetag scenario: "deployment/FR-429/S2"

    test "starts waiting past the hold warn naming the count and the oldest wait", ctx do
      reading(ctx, ["gateway\\tgw-1\\tavailable\\t4600\\t4000", "waiting\\t3\\t1200\\t900"])

      assert {out, 0} = reader(ctx, ["capacity"])
      assert out =~ ~r/^warn sandbox-capacity 3 starts waiting, the oldest for 1200s/
    end

    test "starts waiting within the hold are ok", ctx do
      reading(ctx, ["gateway\\tgw-1\\tavailable\\t4600\\t4000", "waiting\\t3\\t60\\t900"])

      assert {"ok sandbox-capacity" <> _, 0} = reader(ctx, ["capacity"])
    end
  end

  describe "deployment/FR-429/S3" do
    @describetag scenario: "deployment/FR-429/S3"

    test "a release tool without the subcommand warns and leaves the exit code alone", ctx do
      tool(ctx, "echo 'usage' >&2; exit 2")

      assert {out, 0} = reader(ctx, ["capacity"])
      assert out =~ ~r/^warn sandbox-capacity the release does not report capacity/
    end

    test "a product without hosting gets no item", ctx do
      tool(ctx, "exit 0")

      assert {"", 0} = reader(ctx, ["capacity"])
    end
  end
end
