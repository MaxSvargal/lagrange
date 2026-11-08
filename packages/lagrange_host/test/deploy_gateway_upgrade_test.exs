defmodule LagrangeHost.DeployGatewayUpgradeTest do
  @moduledoc "lagrange_hosting's deploy step upgrades the gateway a release needs (`deployment/FR-268`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @step Path.expand("../../lagrange_hosting/priv/bin/gateway-upgrade.sh", __DIR__)
  @host_bin Path.join(LagrangeHost.priv(), "bin")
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
    locked = Path.join(gateway, @locked)
    File.mkdir_p!(Path.join(locked, "bin"))
    stub(Path.join(locked, "bin"), "ex_sandbox_gateway", "#!/bin/sh\n")
    File.write!(Path.join(locked, "GATEWAY_WIRE"), "3 2\n")
    running = Path.join(gateway, "0.9.0-000000000000")
    File.mkdir_p!(running)
    File.write!(Path.join(running, "GATEWAY_WIRE"), "2 1\n")
    File.ln_s!("0.9.0-000000000000", Path.join(gateway, "current"))

    release = Path.join(dir, "opt/releases/#{String.duplicate("c", 40)}")
    File.mkdir_p!(release)
    File.mkdir_p!(Path.join(dir, "run/1001/ex-sandbox"))
    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")
    File.touch!(Path.join(dir, "active"))
    sha = Path.basename(release)
    File.write!(Path.join(dir, "deploy.lock"), "#{sha} 2026-11-09T00:00:00Z\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_PRODUCT", "product"},
      {"LAGRANGE_RELEASE_DIR", release},
      {"LAGRANGE_HOST_BIN", @host_bin},
      {"LAGRANGE_DEPLOY_HELD", sha},
      {"LAGRANGE_BUILD_DIR", build},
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
        args: ["-c", "exec 9>>#{dir}/deploy.lock; flock -n 9 || exit 9; echo held; read -r _"]
      ])

    assert_receive {^holder, {:data, "held\n"}}, 30_000
    on_exit(fn -> if Port.info(holder), do: Port.close(holder) end)

    {:ok, env: env, dir: dir, gateway: gateway, release: release}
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
    assert out =~ "speaks gateway wire 3 and the gateway speaks 2 1"
    assert File.read_link!(Path.join(ctx.gateway, "current")) == @locked
    assert ["restart #{@unit}", "launch probe", "enable #{@unit}"] -- calls(ctx) == []
  end

  @tag scenario: "deployment/FR-268/S1"
  test "a release the running gateway speaks restarts nothing", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "2\n")

    assert {out, 0} = step(ctx)
    assert out =~ "nothing is restarted"
    assert calls(ctx) == ["is-active --quiet #{@unit}"]
    assert File.read_link!(Path.join(ctx.gateway, "current")) == "0.9.0-000000000000"
  end

  @tag scenario: "deployment/FR-268/S2"
  test "a gateway whose probe fails stops the cutover", ctx do
    File.write!(Path.join(ctx.release, "GATEWAY_WIRE"), "3\n")
    File.touch!(Path.join(ctx.dir, "probe-fails"))

    assert {out, 1} = step(ctx)
    assert "disable --now #{@unit}" in calls(ctx)
    assert out =~ "is not active after the switch"
  end

  test "lagrange_hosting declares the step before the cutover" do
    manifest =
      LagrangeHost.Playbook.manifest(Path.dirname(Path.dirname(@step)) <> "/ansible/roles")

    assert manifest.deploy == [before_cutover: ["priv/bin/gateway-upgrade.sh"]]
    assert File.stat!(@step).mode |> Bitwise.band(0o111) != 0
  end
end
