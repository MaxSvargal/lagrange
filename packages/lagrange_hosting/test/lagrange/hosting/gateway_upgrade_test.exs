defmodule Lagrange.Hosting.GatewayUpgradeTest do
  @moduledoc """
  The before_cutover step switches the gateway to the one a release locks whenever another
  runs (`deployment/FR-268`, `deployment/FR-342`) and refuses a cutover onto a release no
  gateway it can switch to speaks (`deployment/FR-222`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.expand("../../../priv/bin", __DIR__)
  @step Path.join(@bin, "gateway-upgrade.sh")
  @locked "1.2.3-abcdef123456"
  @unit "ex-sandbox-gateway.service"

  @flock """
  #!/bin/sh
  exec python3 -c 'import fcntl, sys
  try:
      fcntl.flock(int(sys.argv[2]), fcntl.LOCK_EX | fcntl.LOCK_NB)
  except BlockingIOError:
      sys.exit(1)' "$@"
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub(bin, "flock", @flock)
    stub(bin, "id", "#!/bin/sh\n[ $# -gt 1 ] && echo 1001 || echo 0\n")
    stub(bin, "sleep", "#!/bin/sh\n")

    stub(bin, "systemctl", """
    #!/bin/sh
    echo "$@" >>#{dir}/calls
    [ "$1" = is-active ] && { [ -f #{dir}/active ] || exit 3; }
    [ "$1" = disable ] && rm -f #{dir}/active
    [ "$1" = restart ] && [ -f #{dir}/restart-fails ] && { rm -f #{dir}/restart-fails; exit 1; }
    exit 0
    """)

    stub(bin, "sandbox-launch", """
    #!/bin/sh
    echo "launch $1" >>#{dir}/calls
    [ -f #{dir}/probe-fails ] && exit 1
    exit 0
    """)

    gateway = Path.join(dir, "gateway")
    locked = Path.join(gateway, @locked)
    File.mkdir_p!(Path.join(locked, "bin"))
    stub(Path.join(locked, "bin"), "ex_sandbox_gateway", "#!/bin/sh\n")
    File.write!(Path.join(locked, "GATEWAY_WIRE"), "3 2\n")
    running = Path.join(gateway, "0.9.0-000000000000")
    File.mkdir_p!(Path.join(running, "bin"))
    stub(Path.join(running, "bin"), "ex_sandbox_gateway", "#!/bin/sh\n")
    File.write!(Path.join(running, "GATEWAY_WIRE"), "2 1\n")
    File.ln_s!("0.9.0-000000000000", Path.join(gateway, "current"))

    release = Path.join(dir, "opt/releases/#{String.duplicate("c", 40)}")
    File.mkdir_p!(release)
    File.write!(Path.join(release, "GATEWAY_ID"), @locked <> "\n")
    File.mkdir_p!(Path.join(dir, "run/1001/ex-sandbox"))
    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")
    File.touch!(Path.join(dir, "active"))
    sha = Path.basename(release)
    File.write!(Path.join(dir, "deploy.lock"), "#{sha} 2026-11-09T00:00:00Z\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_PRODUCT", "product"},
      {"LAGRANGE_RELEASE_DIR", release},
      {"LAGRANGE_DEPLOY_HELD", sha},
      {"LAGRANGE_ELIXIR", System.find_executable("elixir")},
      {"LAGRANGE_GATEWAY_ROOT", gateway},
      {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"LAGRANGE_SANDBOX_LAUNCH", Path.join(bin, "sandbox-launch")},
      {"LAGRANGE_RELAUNCH_WINDOW", "1"},
      {"LAGRANGE_CGROUP_ROOT", Path.join(dir, "cgroup")},
      {"LAGRANGE_RUN_ROOT", Path.join(dir, "run")},
      {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "deploy.lock")},
      {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "deploys.log")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "deploy.outcome")}
    ]

    holder =
      Port.open({:spawn_executable, System.find_executable("bash")}, [
        :binary,
        env: Enum.map(env, fn {k, v} -> {to_charlist(k), to_charlist(v)} end),
        args: [
          "-c",
          ~s(exec 9>>"$0"; flock -n 9 || exit 9; echo held; read -r _),
          Path.join(dir, "deploy.lock")
        ]
      ])

    assert_receive {^holder, {:data, "held\n"}}, 30_000
    on_exit(fn -> if Port.info(holder), do: Port.close(holder) end)

    {:ok, env: env, dir: dir, gateway: gateway, release: release, locked: locked}
  end

  defp stub(bin, name, body) do
    File.write!(Path.join(bin, name), body)
    File.chmod!(Path.join(bin, name), 0o755)
  end

  defp step(ctx), do: System.cmd(@step, [], env: ctx.env, stderr_to_stdout: true)

  defp calls(ctx),
    do: ctx.dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  @tag scenario: "deployment/FR-268/S1"
  test "a release the running gateway cannot speak switches the gateway first", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")

    assert {out, 0} = step(ctx)
    assert out =~ "locks #{@locked} and the gateway runs 0.9.0-000000000000"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked
    assert ["restart #{@unit}", "launch probe", "enable #{@unit}"] -- calls(ctx) == []
  end

  @tag scenario: "deployment/FR-342/S1"
  test "a release the running gateway speaks still switches to the gateway it locks", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "2\n")

    assert {out, 0} = step(ctx)
    assert out =~ "locks #{@locked} and the gateway runs 0.9.0-000000000000"
    assert out =~ "the gateway runs #{@locked}, the release locks #{@locked}"
    assert "restart #{@unit}" in calls(ctx)
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked
  end

  @tag scenario: "deployment/FR-342/S2"
  test "a release that locks the running gateway restarts nothing", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_ID"), "0.9.0-000000000000\n")

    assert {out, 0} = step(ctx)
    assert out =~ "locks 0.9.0-000000000000, the gateway it runs; nothing is restarted"
    assert calls(ctx) == ["is-active --quiet #{@unit}"]
  end

  @tag scenario: "deployment/FR-342/S4"
  test "a locked gateway that is not built leaves a gateway that speaks the release", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_ID"), "2.0.0-ffffffffffff\n")
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "2\n")

    assert {out, 0} = step(ctx)

    assert out =~
             "gateway release 2.0.0-ffffffffffff is not built; the running gateway 0.9.0-000000000000 speaks"

    assert calls(ctx) == ["is-active --quiet #{@unit}"]
  end

  @tag scenario: "deployment/FR-342/S5"
  test "a rollback switches back to the gateway its release locks", ctx do
    File.rm!(Path.join(ctx.gateway, "current"))
    File.ln_s!(@locked, Path.join(ctx.gateway, "current"))
    File.write!(Path.join(ctx.release, "GATEWAY_ID"), "0.9.0-000000000000\n")
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "2\n")

    assert {out, 0} = step(ctx)
    assert out =~ "locks 0.9.0-000000000000 and the gateway runs #{@locked}"
    assert "restart #{@unit}" in calls(ctx)
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
  end

  @tag scenario: "deployment/FR-342/S6/switch-fails-after-link"
  test "a switch that fails after the link moved puts the gateway back and stops the cutover",
       ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")
    File.touch!(Path.join(ctx.dir, "restart-fails"))

    assert {out, 1} = step(ctx)
    assert out =~ "current names 0.9.0-000000000000 again"

    assert out =~
             "the cutover stops and the serving release is untouched; the gateway runs 0.9.0-000000000000"

    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
    assert Enum.count(calls(ctx), &(&1 == "restart #{@unit}")) == 2
    assert "enable #{@unit}" in calls(ctx)
  end

  @tag scenario: "deployment/FR-222/S2"
  test "a release without a recorded gateway keeps a running gateway that speaks it", ctx do
    File.rm!(Path.join(ctx.release, "GATEWAY_ID"))
    File.write!(Path.join(ctx.gateway, "0.9.0-000000000000/GATEWAY_WIRE"), "3 2\n")
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")

    assert {out, 0} = step(ctx)

    assert out =~
             "names no gateway release; the running gateway 0.9.0-000000000000 speaks its wire"

    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "2\n")
    assert {_out, 0} = step(ctx)
    refute "restart #{@unit}" in calls(ctx)

    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "4\n")
    assert {out, 1} = step(ctx)
    assert out =~ "speaks gateway wire 4 and the gateway speaks 3 2 (0.9.0-000000000000)"
  end

  test "with no current link the plan says no gateway runs", ctx do
    File.rm!(Path.join(ctx.gateway, "current"))
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")

    assert {out, 0} = step(ctx)
    assert out =~ "locks #{@locked} and no gateway runs (no current link)"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked

    File.rm!(Path.join(ctx.gateway, "current"))
    File.rm!(Path.join(ctx.release, "GATEWAY_ID"))
    assert {out, 1} = step(ctx)
    assert out =~ "no gateway runs (no current link) to keep"
  end

  @tag scenario: "deployment/FR-268/S2"
  test "a gateway whose probe fails stops the cutover", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")
    File.touch!(Path.join(ctx.dir, "probe-fails"))

    assert {out, 1} = step(ctx)
    assert "disable --now #{@unit}" in calls(ctx)
    assert out =~ "is not active after the switch"
  end

  @tag scenario: "deployment/FR-222/S1"
  test "a release no switchable gateway speaks stops the cutover naming both", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")
    File.write!(Path.join(ctx.locked, "GATEWAY_WIRE"), "2 1\n")

    assert {out, 1} = step(ctx)
    assert out =~ "speaks gateway wire 3 and the gateway speaks 2 1"
    assert out =~ "nothing is switched"
    refute "restart #{@unit}" in calls(ctx)
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
  end

  @tag scenario: "deployment/FR-222/S4"
  test "with the gateway unit inactive the step compares nothing", ctx do
    File.rm!(Path.join(ctx.dir, "active"))
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")

    assert {out, 0} = step(ctx)
    assert out =~ "is not running; nothing to upgrade"
    assert calls(ctx) == ["is-active --quiet #{@unit}"]
  end

  @tag scenario: "deployment/FR-222/S3/serving-release-version"
  test "a gateway that drops the serving release's version is not compatible", ctx do
    serving = Path.join(ctx.dir, "serving")
    next = Path.join(ctx.dir, "next")
    File.mkdir_p!(serving)
    File.mkdir_p!(next)
    File.write!(Path.join(serving, "GATEWAY_WIRE"), "2\n")
    File.write!(Path.join(next, "GATEWAY_WIRE"), "4 3\n")

    assert {out, 1} = gateway_sh("gateway_compatible", [serving, next])
    assert out =~ "gateway wire 2 and the gateway speaks 4 3"

    File.write!(Path.join(next, "GATEWAY_WIRE"), "3 2\n")
    assert {"", 0} = gateway_sh("gateway_compatible", [serving, next])
  end

  test "a missing toolchain elixir is named", ctx do
    assert {out, 2} =
             System.cmd(
               "bash",
               ["-c", ~s(. "$0"; gateway_wire "$1"), Path.join(@bin, "gateway.sh"), ctx.release],
               env: [
                 {"LAGRANGE_PRODUCT", "demo"},
                 {"LAGRANGE_ELIXIR", Path.join(ctx.dir, "none")}
               ],
               stderr_to_stdout: true
             )

    assert out =~
             "#{Path.join(ctx.dir, "none")} is missing; run under the pinned toolchain"
  end

  test "without LAGRANGE_ELIXIR the elixir on PATH reads the plan", ctx do
    bin = Path.join(ctx.dir, "path-bin")
    File.mkdir_p!(bin)
    stub(bin, "elixir", "#!/bin/sh\necho 9 8\n")

    assert {"9 8\n", 0} =
             System.cmd(
               "bash",
               ["-c", ~s(. "$0"; gateway_wire "$1"), Path.join(@bin, "gateway.sh"), ctx.release],
               env: [
                 {"LAGRANGE_PRODUCT", "demo"},
                 {"LAGRANGE_ELIXIR", nil},
                 {"PATH", bin <> ":" <> System.get_env("PATH")}
               ]
             )
  end

  test "without an elixir, root reads the plan as the build account through LAGRANGE_AS",
       ctx do
    bin = Path.join(ctx.dir, "as-bin")
    File.mkdir_p!(bin)
    stub(bin, "as", ~s(#!/bin/sh\necho "$1 $2"\n))
    accounts = Path.join(ctx.dir, "accounts.env")
    File.write!(accounts, "LAGRANGE_BUILD_USER=demo-build\nLAGRANGE_AS=#{Path.join(bin, "as")}\n")

    assert {"demo-build elixir\n", 0} =
             System.cmd(
               "bash",
               ["-c", ~s(. "$0"; gateway_wire "$1"), Path.join(@bin, "gateway.sh"), ctx.release],
               env: [
                 {"LAGRANGE_PRODUCT", "demo"},
                 {"LAGRANGE_ELIXIR", Path.join(ctx.dir, "none")},
                 {"LAGRANGE_ACCOUNTS_ENV", accounts}
               ]
             )
  end

  defp as_cutover(ctx, sudo_user \\ "product-deploy") do
    bin = Path.join(ctx.dir, "cutover-bin")
    File.mkdir_p!(bin)
    switch = Path.join(@bin, "gateway-switch.sh")
    stub(bin, "id", ~s(#!/bin/sh\n[ $# -gt 1 ] && echo 1001 || echo "${STUB_UID:-1002}"\n))

    stub(bin, "sudo", """
    #!/bin/sh
    if [ "$1" = -n ] && [ "$2" = "#{switch}" ]; then
      echo "sudo $*" >>"#{ctx.dir}/calls"
      shift
      exec env -u LAGRANGE_PRODUCT -u LAGRANGE_DEPLOY_HELD -u LAGRANGE_GATEWAY_CLIENT \\
        -u LAGRANGE_HOST_BIN -u LAGRANGE_RELEASE_DIR STUB_UID=0 SUDO_USER=#{sudo_user} "$@"
    fi
    echo "refused root call: $*" >>"#{ctx.dir}/calls"
    exit 1
    """)

    stub(bin, "systemctl", """
    #!/bin/sh
    if [ "${STUB_UID:-}" != 0 ] && [ "$1" != is-active ]; then
      echo "refused root call: systemctl $*" >>"#{ctx.dir}/calls"
      exit 1
    fi
    exec "#{Path.join(ctx.dir, "bin/systemctl")}" "$@"
    """)

    File.write!(
      Path.join(ctx.dir, "accounts.env"),
      "LAGRANGE_SERVE_USER=serve\nLAGRANGE_CUTOVER_USER=product-deploy\n"
    )

    env =
      Enum.map(ctx.env, fn
        {"PATH", path} -> {"PATH", bin <> ":" <> path}
        kv -> kv
      end)

    System.cmd(@step, [], env: env, stderr_to_stdout: true)
  end

  @tag scenario: "deployment/FR-1500/S3"
  test "as the cutover account the step switches the gateway through the granted root step",
       ctx do
    assert {out, 0} = as_cutover(ctx)
    assert out =~ "the gateway runs #{@locked}, the release locks #{@locked}"
    assert File.read_link!(Path.join(ctx.dir, "gateway/current")) == @locked
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "refused")), out

    assert "sudo -n #{Path.join(@bin, "gateway-switch.sh")} --product product --held #{Path.basename(ctx.release)} --client #{ctx.release}" in calls(
             ctx
           )

    assert ["restart #{@unit}", "launch probe", "enable #{@unit}"] -- calls(ctx) == []
  end

  @tag scenario: "deployment/FR-1500/S3"
  test "the root step refuses an account that is not the product cutover account", ctx do
    assert {out, 1} = as_cutover(ctx, "other-deploy")
    assert out =~ "other-deploy is not product's cutover account"
    assert File.read_link!(Path.join(ctx.dir, "gateway/current")) == "0.9.0-000000000000"
  end

  test "a release that records no version reads as 2 1", ctx do
    assert gateway_sh("gateway_wire", [ctx.release]) == {"2 1\n", 0}
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")
    assert gateway_sh("gateway_wire", [ctx.release]) == {"3\n", 0}
  end

  test "lagrange_hosting declares its deploy steps and the gateway command" do
    manifest = LagrangeHost.Playbook.manifest(Path.expand("../ansible/roles", @bin))

    assert manifest.deploy == [
             after_build: ["priv/bin/gateway-build.sh"],
             before_cutover: ["priv/bin/gateway-upgrade.sh"],
             root_steps: ["priv/bin/gateway-switch.sh"],
             commands: %{"gateway" => "priv/bin/gateway-switch.sh"}
           ]

    for script <- ~w(gateway-build.sh gateway-upgrade.sh gateway-switch.sh) do
      assert Bitwise.band(File.stat!(Path.join(@bin, script)).mode, 0o111) != 0, script
    end
  end

  defp gateway_sh(fun, args) do
    System.cmd("bash", ["-c", ~s(. "$0"; "$@"), Path.join(@bin, "gateway.sh"), fun | args],
      env: [{"LAGRANGE_PRODUCT", "demo"}, {"LAGRANGE_ELIXIR", System.find_executable("elixir")}],
      stderr_to_stdout: true
    )
  end
end
