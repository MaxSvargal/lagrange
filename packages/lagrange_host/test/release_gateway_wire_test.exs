defmodule LagrangeHost.ReleaseGatewayWireTest do
  @moduledoc "`deployment/FR-222`: a cutover waits for a gateway that speaks the release's wire version."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.expand("../priv/bin", __DIR__)
  @release Path.join(@bin, "release.sh")
  @old String.duplicate("b", 40)
  @new String.duplicate("a", 40)
  @gateway "1.10.0-56441aff58cf"

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    deployed = Path.join(dir, "opt/deployed")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, "none.env"), "")
    release(deployed, @new, "3")

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    echo "$@" >>#{dir}/calls
    case "$1" in
    cat) exit 1 ;;
    is-active)
      [ -f #{dir}/active-$3 ] && exit 0
      exit 3 ;;
    esac
    exit 0
    """)

    File.chmod!(Path.join(bin, "systemctl"), 0o755)
    File.write!(Path.join(bin, "health"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "health"), 0o755)

    {digest, 0} = System.cmd(@release, ["digest", Path.join(deployed, @new)], env: env(dir, bin))

    {:ok, dir: dir, bin: bin, deployed: deployed, digest: String.trim(digest)}
  end

  defp release(deployed, sha, wire) do
    File.mkdir_p!(Path.join(deployed, sha))
    File.write!(Path.join([deployed, sha, "COMMIT"]), sha)
    if wire, do: File.write!(Path.join([deployed, sha, "GATEWAY_WIRE"]), wire <> "\n")
  end

  defp env(dir, bin) do
    [
      {"LAGRANGE_ROOT", Path.join(dir, "opt")},
      {"LAGRANGE_RELEASE", "demo"},
      {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")},
      {"LAGRANGE_SYSTEMCTL", Path.join(bin, "systemctl")},
      {"LAGRANGE_JOURNALCTL", "true"},
      {"LAGRANGE_SLOT_HEALTH", Path.join(bin, "health")},
      {"LAGRANGE_EDGE_SETTLE", "0"},
      {"LAGRANGE_DEPLOY_MARKER", Path.join(dir, "marker")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "outcome")},
      {"LAGRANGE_GATEWAY_ROOT", Path.join(dir, "gateway")}
    ]
  end

  defp serve_old(ctx, wire) do
    release(ctx.deployed, @old, wire)
    File.ln_s!(@old, Path.join(ctx.deployed, "current"))
    File.ln_s!(@old, Path.join(ctx.deployed, "slot-b"))
    File.write!(Path.join(ctx.dir, "active-demo@b.service"), "")
  end

  defp run_gateway(ctx, wire, active?) do
    root = Path.join(ctx.dir, "gateway")
    File.mkdir_p!(Path.join(root, @gateway))
    if wire, do: File.write!(Path.join([root, @gateway, "GATEWAY_WIRE"]), wire <> "\n")
    File.ln_s!(@gateway, Path.join(root, "current"))
    if active?, do: File.write!(Path.join(ctx.dir, "active-ex-sandbox-gateway.service"), "")
  end

  defp release_sh(ctx, args) do
    System.cmd(@release, args, env: env(ctx.dir, ctx.bin), stderr_to_stdout: true)
  end

  defp calls(ctx), do: File.read!(Path.join(ctx.dir, "calls"))
  defp current(ctx), do: File.read_link!(Path.join(ctx.deployed, "current"))

  defp gateway_sh(fun, args) do
    System.cmd("bash", ["-c", ~s(. "$0"; "$@"), Path.join(@bin, "gateway.sh"), fun | args],
      env: [{"LAGRANGE_PRODUCT", "demo"}],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "deployment/FR-222/S1"
  test "S1: a release ahead of the running gateway switches nothing and names the step", ctx do
    serve_old(ctx, nil)
    run_gateway(ctx, nil, true)

    assert {out, 1} = release_sh(ctx, ["activate", @new, ctx.digest])
    assert out =~ "gateway wire 3 and the gateway speaks 2 1"
    assert out =~ "mix host.gateway"
    refute calls(ctx) =~ "start "
    assert current(ctx) == @old
  end

  @tag scenario: "deployment/FR-222/S1"
  test "S1: a rollback onto a release ahead of the gateway switches nothing", ctx do
    serve_old(ctx, "2 1")
    File.ln_s!(@new, Path.join(ctx.deployed, "previous"))
    run_gateway(ctx, "2 1", true)

    assert {out, 1} = release_sh(ctx, ["rollback"])
    assert out =~ "gateway wire 3 and the gateway speaks 2 1"
    refute calls(ctx) =~ "start "
    assert current(ctx) == @old
  end

  @tag scenario: "deployment/FR-222/S2"
  test "S2: a gateway one version ahead takes the new release and the rollback", ctx do
    serve_old(ctx, "2")
    run_gateway(ctx, "3 2", true)

    assert {_, 0} = release_sh(ctx, ["activate", @new, ctx.digest])
    assert current(ctx) == @new

    assert {_, 0} = release_sh(ctx, ["rollback"])
    assert current(ctx) == @old
  end

  @tag scenario: "deployment/FR-222/S3"
  test "S3: a gateway that drops the serving release's version is not compatible", ctx do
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

  @tag scenario: "deployment/FR-222/S4"
  test "S4: with the gateway unit inactive the deploy compares nothing", ctx do
    serve_old(ctx, nil)
    run_gateway(ctx, nil, false)

    assert {_, 0} = release_sh(ctx, ["activate", @new, ctx.digest])
    assert calls(ctx) =~ "start demo@a.service"
    assert current(ctx) == @new
  end

  test "a release that records no version reads as 2 1", ctx do
    assert gateway_sh("gateway_wire", [ctx.dir]) == {"2 1\n", 0}
    assert gateway_sh("gateway_wire", [Path.join(ctx.deployed, @new)]) == {"3\n", 0}
  end
end
