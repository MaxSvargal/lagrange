defmodule LagrangeHost.DeployLockTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock Path.join(LagrangeHost.priv(), "bin/deploy-lock.sh")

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
    File.write!(Path.join(bin, "flock"), @flock)
    File.chmod!(Path.join(bin, "flock"), 0o755)

    env = [
      {~c"PATH", String.to_charlist(bin <> ":" <> System.get_env("PATH"))},
      {~c"LAGRANGE_DEPLOY_LOCK", String.to_charlist(Path.join(dir, "run/deploy.lock"))},
      {~c"LAGRANGE_DEPLOY_LOG", String.to_charlist(Path.join(dir, "log/deploys.log"))},
      {~c"LAGRANGE_DEPLOY_OUTCOME", String.to_charlist(Path.join(dir, "run/deploy.outcome"))},
      {~c"SUDO_USER", ~c"max"}
    ]

    {:ok, env: env, log: Path.join(dir, "log/deploys.log"), dir: dir}
  end

  defp script(sha, body) do
    """
    set -euo pipefail
    . #{@lock}
    deploy_begin #{sha} || exit 1
    #{body}
    """
  end

  defp deploy(ctx, sha, body) do
    System.cmd("bash", ["-c", script(sha, body)],
      env: Enum.map(ctx.env, fn {k, v} -> {to_string(k), to_string(v)} end),
      stderr_to_stdout: true
    )
  end

  defp hold(ctx, sha) do
    Port.open({:spawn_executable, System.find_executable("bash")}, [
      :binary,
      :exit_status,
      env: ctx.env,
      args: ["-c", script(sha, "echo held; read -r _")]
    ])
  end

  describe "deployment/FR-081: deploys run one at a time and leave a record" do
    test "S1: a second deploy is refused naming the first, before it does any work", ctx do
      marker = Path.join(ctx.dir, "ran")
      first = hold(ctx, "aaa111")
      assert_receive {^first, {:data, "held\n"}}, 10_000

      assert {out, 1} = deploy(ctx, "bbb222", "touch #{marker}")
      assert out =~ "another deploy is running: aaa111 since 20"
      refute File.exists?(marker)

      Port.command(first, "go\n")
      assert_receive {^first, {:exit_status, 0}}, 10_000
      assert [line] = ctx.log |> File.read!() |> String.split("\n", trim: true)
      assert line =~ ~r/^aaa111 max 20\S+ 20\S+ ok$/
    end

    test "S2: a deploy that stops is recorded as failed", ctx do
      assert {_, 1} = deploy(ctx, "ccc333", "echo building; exit 1")
      assert File.read!(ctx.log) =~ ~r/^ccc333 max \S+ \S+ failed$/
    end

    test "a switch that left the degraded outcome is recorded as degraded", ctx do
      outcome = Path.join(ctx.dir, "run/deploy.outcome")

      assert {_, 0} = deploy(ctx, "ddd444", "echo degraded >#{outcome}")
      assert File.read!(ctx.log) =~ ~r/^ddd444 max \S+ \S+ degraded$/
    end
  end

  describe "deployment/FR-209/S8: builds take turns across the host" do
    setup ctx do
      lock = Path.join(ctx.dir, "run/build.lock")
      ledger = Path.join(ctx.dir, "host.json")
      File.mkdir_p!(Path.dirname(lock))
      File.write!(lock, "")
      File.write!(ledger, "{}")

      env =
        ctx.env ++
          [
            {~c"LAGRANGE_BUILD_LOCK", String.to_charlist(lock)},
            {~c"LAGRANGE_HOST_LEDGER", String.to_charlist(ledger)}
          ]

      {:ok, env: env, ledger: ledger}
    end

    defp build(ctx, body) do
      System.cmd("bash", ["-c", "set -euo pipefail\n. #{@lock}\n#{body}"],
        env: Enum.map(ctx.env, fn {k, v} -> {to_string(k), to_string(v)} end),
        stderr_to_stdout: true
      )
    end

    defp building(ctx) do
      Port.open({:spawn_executable, System.find_executable("bash")}, [
        :binary,
        :exit_status,
        env: ctx.env,
        args: ["-c", ". #{@lock}\nbuild_lock && echo building\nread -r _\nbuild_unlock"]
      ])
    end

    @tag subject: "deployment/FR-209/S8"
    test "a second product's build waits for the one holding the host's lock", ctx do
      first = building(ctx)
      assert_receive {^first, {:data, "building\n"}}, 10_000

      {out, _} = build(ctx, "build_lock; echo built")
      assert out =~ "another product builds on this host; waiting for"

      Port.command(first, "go\n")
      assert_receive {^first, {:exit_status, 0}}, 10_000
      assert {"built\n", 0} = build(ctx, "build_lock; echo built")
    end

    test "a host without a ledger takes no build lock", ctx do
      File.rm!(ctx.ledger)
      first = building(ctx)
      assert_receive {^first, {:data, "building\n"}}, 10_000
      assert {"built\n", 0} = build(ctx, "build_lock; echo built")
      Port.command(first, "go\n")
      assert_receive {^first, {:exit_status, 0}}, 10_000
    end
  end
end
