defmodule Lagrange.Hosting.HostGatewayTest do
  @moduledoc "The platform's gateway step switches, probes and reports (`deployment/FR-233/S1`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-233/S1"

  @script Path.expand("../../../priv/bin/gateway-switch.sh", __DIR__)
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
    [ "$1" = restart ] && [ -f #{dir}/restart-fails ] && { rm -f #{dir}/restart-fails; exit 1; }
    exit 0
    """)

    stub(bin, "sandbox-launch", """
    #!/bin/sh
    echo "launch $1" >>#{dir}/calls
    [ -f #{dir}/probe-fails ] && exit 1
    [ -f #{dir}/probe-fails-once ] && { rm -f #{dir}/probe-fails-once; exit 1; }
    exit 0
    """)

    serving = Path.join(dir, "opt/deployed/#{String.duplicate("b", 40)}")
    File.mkdir_p!(serving)
    File.write!(Path.join(serving, "GATEWAY_ID"), @locked <> "\n")
    File.ln_s!(Path.basename(serving), Path.join(dir, "opt/deployed/current"))

    gateway = Path.join(dir, "gateway")
    File.mkdir_p!(Path.join([gateway, @locked, "bin"]))
    File.write!(Path.join([gateway, @locked, "bin/ex_sandbox_gateway"]), "#!/bin/sh\n")
    File.chmod!(Path.join([gateway, @locked, "bin/ex_sandbox_gateway"]), 0o755)
    File.ln_s!("0.9.0-000000000000", Path.join(gateway, "current"))

    slice =
      Path.join(
        dir,
        "cgroup/user.slice/user-1001.slice/user@1001.service/product.slice/product-sandbox.slice"
      )

    for scope <- ["a.scope", "b.scope"], do: File.mkdir_p!(Path.join(slice, scope))

    run = Path.join(dir, "run/1001/ex-sandbox")
    File.mkdir_p!(run)

    {_, 0} =
      System.cmd(
        "python3",
        ["-I", "-c", "import socket; socket.socket(socket.AF_UNIX).bind('gateway.sock')"],
        cd: run
      )

    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_PRODUCT", "product"},
      {"LAGRANGE_ROOT", Path.join(dir, "opt")},
      {"LAGRANGE_ELIXIR", System.find_executable("elixir")},
      {"LAGRANGE_GATEWAY_ROOT", gateway},
      {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"LAGRANGE_SANDBOX_LAUNCH", Path.join(bin, "sandbox-launch")},
      {"LAGRANGE_RELAUNCH_WINDOW", "1"},
      {"LAGRANGE_CGROUP_ROOT", Path.join(dir, "cgroup")},
      {"LAGRANGE_RUN_ROOT", Path.join(dir, "run")},
      {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "deploy.lock")},
      {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "deploys.log")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "deploy.outcome")},
      {"SUDO_USER", "max"}
    ]

    {:ok, env: env, dir: dir, gateway: gateway, serving: serving}
  end

  defp stub(bin, name, body) do
    File.write!(Path.join(bin, name), body)
    File.chmod!(Path.join(bin, name), 0o755)
  end

  defp switch(ctx), do: System.cmd("bash", [@script], env: ctx.env, stderr_to_stdout: true)

  defp calls(ctx),
    do: ctx.dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  defp outcome(ctx) do
    ctx.dir
    |> Path.join("deploys.log")
    |> File.read!()
    |> String.trim()
    |> String.split(" ")
    |> List.last()
  end

  test "a passing probe enables the unit and reports the relaunch count", ctx do
    File.touch!(Path.join(ctx.dir, "active"))

    assert {out, 0} = switch(ctx)
    assert out =~ "switch to #{@locked} from 0.9.0-000000000000 with 2 sandboxes running"
    assert out =~ "#{@locked}: relaunched 2 of 2 sandboxes"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked

    assert ["is-active --quiet #{@unit}", "restart #{@unit}", "launch probe", "enable #{@unit}"] =
             calls(ctx)

    assert outcome(ctx) == "gateway"
  end

  @tag scenario: "deployment/FR-342/S7"
  test "a failing probe puts the previous gateway back and refuses the switch", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.touch!(Path.join(ctx.dir, "probe-fails-once"))

    assert {out, 1} = switch(ctx)
    assert out =~ "switch refused: new gateway failed its probe; previous gateway restored"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"

    assert [
             "is-active --quiet #{@unit}",
             "restart #{@unit}",
             "launch probe",
             "enable #{@unit}",
             "restart #{@unit}",
             "launch probe"
           ] = calls(ctx)

    assert outcome(ctx) == "failed"
  end

  @tag scenario: "deployment/FR-342/S7"
  test "a previous gateway that fails its probe too is disabled and records degraded", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.touch!(Path.join(ctx.dir, "probe-fails"))

    assert {out, 0} = switch(ctx)
    assert out =~ "0.9.0-000000000000 failed its probe too; stopped and disabled"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
    assert "disable --now #{@unit}" in calls(ctx)
    assert outcome(ctx) == "degraded"
  end

  @tag scenario: "deployment/FR-091/S5"
  test "a failing probe with no gateway running before disables the unit and records degraded",
       ctx do
    File.touch!(Path.join(ctx.dir, "probe-fails"))

    assert {out, 0} = switch(ctx)

    assert out =~
             "no previous gateway ran; stopped and disabled, so the platform launches sandboxes itself"

    assert out =~ "WARNING: the platform's own sandbox launch also fails"
    assert "disable --now #{@unit}" in calls(ctx)
    refute "enable #{@unit}" in calls(ctx)
    assert outcome(ctx) == "degraded"
  end

  @tag scenario: "deployment/FR-222/S3"
  test "a gateway that drops the serving wire version is refused before the restart", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.write!(Path.join(ctx.serving, "GATEWAY_WIRE"), "2\n")
    File.write!(Path.join([ctx.gateway, @locked, "GATEWAY_WIRE"]), "4 3\n")

    assert {out, 1} = switch(ctx)

    assert out =~
             "the release #{Path.basename(ctx.serving)} speaks gateway wire 2 and " <>
               "the gateway speaks 4 3 (#{@locked}); nothing is switched"

    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
    refute File.exists?(Path.join(ctx.dir, "calls"))
    assert outcome(ctx) == "failed"
  end

  @tag scenario: "deployment/FR-222/S3"
  test "a cutover's gateway must speak the serving release's wire too", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.write!(Path.join(ctx.serving, "GATEWAY_WIRE"), "2\n")
    File.write!(Path.join([ctx.gateway, @locked, "GATEWAY_WIRE"]), "4 3\n")
    next = Path.join(ctx.dir, "opt/releases/next")
    File.mkdir_p!(next)
    File.write!(Path.join(next, "GATEWAY_ID"), @locked <> "\n")
    File.write!(Path.join(next, "GATEWAY_WIRE"), "4\n")
    env = [{"LAGRANGE_GATEWAY_CLIENT", next} | ctx.env]

    assert {out, 1} = System.cmd("bash", [@script], env: env, stderr_to_stdout: true)
    assert out =~ "the release #{Path.basename(ctx.serving)} speaks gateway wire 2"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
    refute File.exists?(Path.join(ctx.dir, "calls"))
  end

  @tag scenario: "deployment/FR-342/S6"
  test "a restart that fails puts the previous gateway back and restarts it", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.touch!(Path.join(ctx.dir, "restart-fails"))

    assert {out, 1} = switch(ctx)

    assert out =~
             "the switch to #{@locked} failed (exit 1); current names 0.9.0-000000000000 again"

    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"

    assert [_, "restart #{@unit}", "enable #{@unit}", "restart #{@unit}" | _] = calls(ctx)
    assert outcome(ctx) == "failed"
  end

  test "a serving release that records no gateway is refused", ctx do
    File.rm!(Path.join(ctx.serving, "GATEWAY_ID"))

    assert {out, 1} = switch(ctx)

    assert out =~
             "#{Path.basename(ctx.serving)} records no gateway release (GATEWAY_ID); deploy first"
  end

  @tag scenario: "deployment/FR-266/S1"
  test "a current link to an older release directory is replaced, not entered", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    File.rm!(Path.join(ctx.gateway, "current"))
    File.mkdir_p!(Path.join(ctx.gateway, "1.10.0-aaaa"))
    File.ln_s!("1.10.0-aaaa", Path.join(ctx.gateway, "current"))

    assert {_out, 0} = switch(ctx)
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked
    assert File.ls!(Path.join(ctx.gateway, "1.10.0-aaaa")) == []
  end

  @tag scenario: "deployment/FR-266/S2"
  test "a link that does not move stops the switch before the restart", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    bin = Path.join(ctx.dir, "bin")
    stub(bin, "perl", "#!/bin/sh\nexit 0\n")

    assert {out, 1} = switch(ctx)
    assert out =~ "current names 0.9.0-000000000000, not #{@locked}; nothing is restarted"
    refute "restart #{@unit}" in calls(ctx)
  end
end
