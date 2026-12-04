defmodule LagrangeHost.GatewayAdoptScriptTest do
  @moduledoc "The gateway step's adoption call, with a stub release command (`deployment/FR-225/S3`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-225/S3"

  @bin Path.expand("../../lagrange_hosting/priv/bin", __DIR__)
  @socket "/run/user/1001/ex-sandbox/gateway.sock"

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    {:ok, dir: dir, bin: bin, host_eval: Path.join(bin, "host-eval")}
  end

  defp stub(path, body) do
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  # The release command: records the Elixir it is handed and answers `reply`.
  defp release(ctx, reply, status \\ 0) do
    stub(ctx.host_eval, """
    #!/bin/sh
    cat >>"#{ctx.dir}/evals"
    printf '%s\\n' "#{reply}"
    exit #{status}
    """)
  end

  defp adopt(ctx, socket \\ @socket) do
    System.cmd(
      "bash",
      ["-c", ~s(. "$0"; gateway_adopt "$1"), Path.join(@bin, "gateway.sh"), socket],
      env: [{"LAGRANGE_PRODUCT", "product"}, {"LAGRANGE_HOST_EVAL", ctx.host_eval}],
      stderr_to_stdout: true
    )
  end

  defp evals(ctx) do
    case File.read(Path.join(ctx.dir, "evals")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  describe "gateway_adopt" do
    test "hands the release the socket and passes when every sandbox moved", ctx do
      release(ctx, "moved 3 of 3")

      assert {"moved 3 of 3\n", 0} = adopt(ctx)

      assert evals(ctx) == [
               ~s[IO.puts(Lagrange.Hosting.Extension.adopt_gateway("#{@socket}").summary)]
             ]
    end

    test "fails and names the sandbox that did not move", ctx do
      release(ctx, "moved 2 of 3; not moved: abc")

      assert {"moved 2 of 3; not moved: abc\n", 1} = adopt(ctx)
    end

    test "fails when the release does not answer", ctx do
      release(ctx, "host-eval: no slot of product serves", 2)

      assert {out, 1} = adopt(ctx)
      assert out =~ "no slot of product serves"
    end

    test "refuses a path it cannot hand the release as a string, and calls nothing", ctx do
      release(ctx, "moved 0 of 0")

      assert {out, 2} = adopt(ctx, ~s(/run/"x".sock))
      assert out =~ "is not a socket path"
      assert evals(ctx) == []
    end
  end

  describe "gateway-switch.sh with no gateway running before" do
    @locked "1.2.3-abcdef123456"

    @flock """
    #!/bin/sh
    exec python3 -c 'import fcntl, sys
    try:
        fcntl.flock(int(sys.argv[2]), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(1)' "$@"
    """

    setup ctx do
      %{dir: dir, bin: bin} = ctx
      stub(Path.join(bin, "flock"), @flock)
      stub(Path.join(bin, "id"), "#!/bin/sh\n[ $# -gt 1 ] && echo 1001 || echo 0\n")
      stub(Path.join(bin, "sleep"), "#!/bin/sh\n")

      stub(Path.join(bin, "systemctl"), """
      #!/bin/sh
      echo "$@" >>"#{dir}/calls"
      [ "$1" = is-active ] && exit 3
      exit 0
      """)

      stub(Path.join(bin, "sandbox-launch"), """
      #!/bin/sh
      [ -f "#{dir}/probe-fails" ] && exit 1
      exit 0
      """)

      serving = Path.join(dir, "opt/deployed/#{String.duplicate("b", 40)}")
      File.mkdir_p!(serving)
      File.write!(Path.join(serving, "GATEWAY_ID"), @locked <> "\n")
      File.ln_s!(Path.basename(serving), Path.join(dir, "opt/deployed/current"))

      gateway = Path.join(dir, "gateway")
      File.mkdir_p!(Path.join([gateway, @locked, "bin"]))
      stub(Path.join([gateway, @locked, "bin/ex_sandbox_gateway"]), "#!/bin/sh\n")

      slice =
        Path.join(
          dir,
          "cgroup/user.slice/user-1001.slice/user@1001.service/product.slice/product-sandbox.slice"
        )

      for scope <- ["a.scope", "b.scope"], do: File.mkdir_p!(Path.join(slice, scope))
      File.mkdir_p!(Path.join(dir, "run/1001/ex-sandbox"))
      File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")

      env = [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_PRODUCT", "product"},
        {"LAGRANGE_ROOT", Path.join(dir, "opt")},
        {"LAGRANGE_ELIXIR", System.find_executable("elixir")},
        {"LAGRANGE_GATEWAY_ROOT", gateway},
        {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
        {"LAGRANGE_SANDBOX_LAUNCH", Path.join(bin, "sandbox-launch")},
        {"LAGRANGE_HOST_EVAL", ctx.host_eval},
        {"LAGRANGE_CGROUP_ROOT", Path.join(dir, "cgroup")},
        {"LAGRANGE_RUN_ROOT", Path.join(dir, "run")},
        {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "deploy.lock")},
        {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "deploys.log")},
        {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "deploy.outcome")},
        {"SUDO_USER", "max"}
      ]

      {:ok, env: env, socket: Path.join(dir, "run/1001/ex-sandbox/gateway.sock")}
    end

    @tag subject: "deployment/FR-225/S3"
    test "a gateway that fails its probe is handed no sandbox", ctx do
      release(ctx, "moved 2 of 2")
      File.touch!(Path.join(ctx.dir, "probe-fails"))

      assert {out, 0} = switch(ctx)
      assert out =~ "stopped and disabled, so the platform launches sandboxes itself"
      assert evals(ctx) == []
      assert outcome(ctx) == "degraded"
    end

    test "a gateway that passes its probe gets the platform's sandboxes", ctx do
      release(ctx, "moved 2 of 2")

      assert {out, 0} = switch(ctx)
      assert out =~ "gateway: #{@locked}: up; moved 2 of 2"

      assert evals(ctx) == [
               ~s[IO.puts(Lagrange.Hosting.Extension.adopt_gateway("#{ctx.socket}").summary)]
             ]

      assert outcome(ctx) == "gateway"
    end

    test "fewer sandboxes moved than found records degraded", ctx do
      release(ctx, "moved 1 of 2; not moved: abc")

      assert {out, 0} = switch(ctx)
      assert out =~ "did not all move to it: moved 1 of 2; not moved: abc"
      assert outcome(ctx) == "degraded"
    end
  end

  defp switch(ctx) do
    System.cmd("bash", [Path.join(@bin, "gateway-switch.sh")],
      env: ctx.env,
      stderr_to_stdout: true
    )
  end

  defp outcome(ctx) do
    ctx.dir
    |> Path.join("deploys.log")
    |> File.read!()
    |> String.trim()
    |> String.split(" ")
    |> List.last()
  end
end
