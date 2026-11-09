defmodule LagrangeHost.DescriptorsTest do
  @moduledoc "`deployment/FR-213` and `deployment/FR-220`: the descriptor headroom of the release slots and of the units an extension names."
  # Sync: cwd -- host.probe reads the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "platform/files/product-descriptors")
  @alert_tests Path.join(LagrangeHost.package_roles(), "alerting/tests")
  @gateway "ex-sandbox-gateway.service"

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
    {:ok, bin: bin, proc: Path.join(dir, "proc"), dir: dir}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp process(ctx, pid, open, soft) do
    fd = Path.join([ctx.proc, to_string(pid), "fd"])
    File.mkdir_p!(fd)
    for n <- 1..open//1, do: File.write!(Path.join(fd, to_string(n)), "")

    File.write!(Path.join([ctx.proc, to_string(pid), "limits"]), """
    Limit                     Soft Limit           Hard Limit           Units
    Max processes             63408                63408                processes
    Max open files            #{soft}                 524288               files
    """)
  end

  defp active(ctx, pids) do
    cases =
      Enum.map_join(pids, "\n", fn {unit, pid} ->
        "  #{unit}) printf 'ActiveState=active\\nMainPID=#{pid}\\n' ;;"
      end)

    stub(ctx.bin, "systemctl", """
    case "$2" in
    #{cases}
      *) printf 'ActiveState=inactive\\nMainPID=0\\n' ;;
    esac
    """)
  end

  defp descriptors(ctx, units, args \\ []) do
    System.cmd("python3", ["-I", @script | args],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_PROC", ctx.proc},
        {"LAGRANGE_DESCRIPTOR_UNITS", Enum.join(units, " ")}
      ],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-213/S1" do
    @describetag scenario: "deployment/FR-213/S1"

    @tag subject: "deployment/FR-213/S1"
    test "a unit at 80% of its soft limit fails with its counts and nothing else", ctx do
      process(ctx, 4242, 8, 10)
      active(ctx, [{@gateway, 4242}])

      assert {out, 1} = descriptors(ctx, [@gateway])
      assert out == "fail descriptors:#{@gateway} 8 of 10 open (80%), at or above 80%\n"
    end

    @tag subject: "deployment/FR-213/S1"
    test "host.probe reports the reader's items and fails naming the unit's logs", ctx do
      root = Path.join(ctx.dir, "product")
      File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
      File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), @inventory)
      test = self()

      runner = fn "ssh", [_target, command], _opts ->
        send(test, {:remote, command})

        if command =~ "-descriptors",
          do: {"fail descriptors:#{@gateway} 900 of 1024 open (87%), at or above 80%\n", 1},
          else: {"", 0}
      end

      out =
        capture_io(fn ->
          error =
            assert_raise Mix.Error, fn ->
              File.cd!(root, fn -> Mix.Tasks.Host.Probe.run(["--json"], runner: runner) end)
            end

          assert error.message =~ "next: mix host.logs #{@gateway}"
        end)

      items = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

      assert [%{"item" => "sandbox-launch", "status" => "ok"}, gateway] = items
      assert gateway["status"] == "fail"
      assert gateway["detail"] == "900 of 1024 open (87%), at or above 80%"
      assert_received {:remote, "sudo /usr/local/bin/demo-descriptors"}
    end
  end

  describe "deployment/FR-213/S2" do
    @describetag scenario: "deployment/FR-213/S2"

    @tag subject: "deployment/FR-213/S2"
    test "a unit below 80% passes and an inactive unit is not counted", ctx do
      process(ctx, 4242, 7, 10)
      active(ctx, [{@gateway, 4242}])

      assert {out, 0} = descriptors(ctx, [@gateway, "other.service"])
      assert out == "ok descriptors:#{@gateway} 7 of 10 open (70%)\n"
      assert {"", 0} = descriptors(ctx, [])
    end

    @tag subject: "deployment/FR-213/S2"
    test "the record holds the counts the alert reads", ctx do
      process(ctx, 4242, 3, 65_536)
      active(ctx, [{@gateway, 4242}])
      record = Path.join(ctx.dir, "descriptors.json")

      assert {"", 0} = descriptors(ctx, [@gateway], ["record", record])

      assert [%{"unit" => @gateway, "pid" => 4242, "open" => 3, "limit" => 65_536}] =
               record |> File.read!() |> JSON.decode!()

      assert File.stat!(record).mode |> Bitwise.band(0o777) == 0o644
    end
  end

  defp rendered(
         ctx,
         slots \\ ~s({"lagrange_default_slot_table": {"a": {"port_base": 4000}, "b": {"port_base": 4100}}})
       ) do
    dest = Path.join(ctx.dir, "shop-descriptors")
    defaults = "@" <> Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")

    vars = [
      slots,
      ~s({"lagrange_descriptor_units": ["#{@gateway}"]}),
      "lagrange_release_name=shop"
    ]

    {out, status} =
      System.cmd(LagrangeHost.priv() <> "/bin/render.sh", [@script, dest, defaults | vars],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    dest
  end

  defp run_rendered(ctx, script, args) do
    System.cmd("python3", ["-I", script | args],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_PROC", ctx.proc},
        {"LAGRANGE_DESCRIPTOR_UNITS", nil}
      ],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-220/S1" do
    @describetag scenario: "deployment/FR-220/S1"

    @tag subject: "deployment/FR-220/S1"
    test "the rendered reader counts each release slot and fails one at 85%", ctx do
      script = rendered(ctx)
      process(ctx, 5151, 85, 100)
      process(ctx, 4242, 3, 100)
      active(ctx, [{"shop@a.service", 5151}, {@gateway, 4242}])

      assert {out, 1} = run_rendered(ctx, script, [])

      assert out ==
               "fail descriptors:shop@a.service 85 of 100 open (85%), at or above 80%\n" <>
                 "ok descriptors:#{@gateway} 3 of 100 open (3%)\n"

      record = Path.join(ctx.dir, "descriptors.json")
      assert {"", 0} = run_rendered(ctx, script, ["record", record])

      assert ["shop@a.service", @gateway] =
               record |> File.read!() |> JSON.decode!() |> Enum.map(& &1["unit"])
    end

    @tag subject: "deployment/FR-220/S1"
    test "a guest's reader, rendered outside the product loop, counts its own entry's slots",
         ctx do
      script =
        rendered(
          ctx,
          ~s({"lagrange_host_owner": "demo", "lagrange_products": [{"name": "shop", "slots": {"c": {"port_base": 4200}}}]})
        )

      process(ctx, 5151, 85, 100)
      active(ctx, [{"shop@c.service", 5151}])

      assert {out, 1} = run_rendered(ctx, script, [])
      assert out == "fail descriptors:shop@c.service 85 of 100 open (85%), at or above 80%\n"
    end
  end

  describe "deployment/FR-220/S2" do
    @describetag scenario: "deployment/FR-220/S2"

    @tag subject: "deployment/FR-220/S2"
    test "the alert goes critical for a release slot above 80% of its limit" do
      assert {out, 0} =
               System.cmd(
                 "python3",
                 ["-m", "unittest", "discover", "-s", @alert_tests, "-k", "release_slot"],
                 env: [{"PYTHONDONTWRITEBYTECODE", "1"}],
                 stderr_to_stdout: true
               )

      assert out =~ "Ran 1 test"
    end
  end

  describe "deployment/FR-213/S4" do
    @describetag scenario: "deployment/FR-213/S4"

    @tag subject: "deployment/FR-213/S4"
    test "the alert warns at half the limit, escalates at 80% and reads only a fresh record" do
      assert {out, 0} =
               System.cmd(
                 "python3",
                 [
                   "-m",
                   "unittest",
                   "discover",
                   "-s",
                   @alert_tests,
                   "-k",
                   "gateway",
                   "-k",
                   "descriptor"
                 ],
                 env: [{"PYTHONDONTWRITEBYTECODE", "1"}],
                 stderr_to_stdout: true
               )

      assert out =~ "Ran 4 tests"
    end
  end
end
