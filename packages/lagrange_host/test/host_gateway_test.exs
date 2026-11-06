defmodule LagrangeHost.HostGatewayTest do
  @moduledoc "The platform's gateway step switches, probes and reports (`deployment/FR-233/S1`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-233/S1"

  @script Path.join(LagrangeHost.priv(), "bin/gateway-switch.sh")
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
    exit 0
    """)

    stub(bin, "sandbox-launch", """
    #!/bin/sh
    echo "launch $1" >>#{dir}/calls
    [ -f #{dir}/probe-fails ] && exit 1
    exit 0
    """)

    build = Path.join(dir, "build")
    File.mkdir_p!(Path.join(build, "deps/ex_sandbox"))
    File.write!(Path.join(build, "deps/ex_sandbox/mix.exs"), ~s|  @version "1.2.3"\n|)

    File.write!(
      Path.join(build, "mix.lock"),
      ~s|  "ex_sandbox": {:git, "https://example.test/ex_sandbox.git", "abcdef123456abcdef12", []},\n|
    )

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
      {"LAGRANGE_BUILD_DIR", build},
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

    {:ok, env: env, dir: dir, gateway: gateway}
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
    assert out =~ "switch to #{@locked} with 2 sandboxes running"
    assert out =~ "#{@locked}: relaunched 2 of 2 sandboxes"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked

    assert ["is-active --quiet #{@unit}", "restart #{@unit}", "launch probe", "enable #{@unit}"] =
             calls(ctx)

    assert outcome(ctx) == "gateway"
  end

  test "a failing probe disables the unit and records degraded", ctx do
    File.touch!(Path.join(ctx.dir, "probe-fails"))

    assert {out, 0} = switch(ctx)
    assert out =~ "stopped and disabled, so the platform launches sandboxes itself"
    assert out =~ "WARNING: the platform's own sandbox launch also fails"
    assert "disable --now #{@unit}" in calls(ctx)
    refute "enable #{@unit}" in calls(ctx)
    assert outcome(ctx) == "degraded"
  end

  @tag scenario: "deployment/FR-222/S3"
  test "a gateway that drops the serving wire version is refused before the restart", ctx do
    File.touch!(Path.join(ctx.dir, "active"))
    serving = Path.join(ctx.dir, "opt/deployed/#{String.duplicate("b", 40)}")
    File.mkdir_p!(serving)
    File.write!(Path.join(serving, "GATEWAY_WIRE"), "2\n")
    File.ln_s!(Path.basename(serving), Path.join(ctx.dir, "opt/deployed/current"))
    File.write!(Path.join([ctx.gateway, @locked, "GATEWAY_WIRE"]), "4 3\n")
    env = [{"LAGRANGE_ROOT", Path.join(ctx.dir, "opt")} | ctx.env]

    assert {out, 1} = System.cmd("bash", [@script], env: env, stderr_to_stdout: true)

    assert out =~
             "the serving release #{Path.basename(serving)} speaks gateway wire 2 and " <>
               "the gateway speaks 4 3 (#{@locked}); nothing is switched"

    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
    refute File.exists?(Path.join(ctx.dir, "calls"))
    assert outcome(ctx) == "failed"
  end

  test "the task runs the script under the build's framework checkout as the product" do
    config = %{release: "product"}

    assert LagrangeHost.host_command(config, :gateway) == [
             "sudo",
             "-n",
             "env",
             "LAGRANGE_PRODUCT=product",
             "/opt/product/build/deps/lagrange/packages/lagrange_host/priv/bin/gateway-switch.sh"
           ]
  end
end
