defmodule LagrangeHost.DeployStepsTest do
  @moduledoc "Deploy steps a manifest declares run around the cutover (`deployment/FR-273`, `FR-274`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.join(LagrangeHost.priv(), "bin")

  @flock """
  #!/bin/sh
  exec python3 -c 'import fcntl, sys
  try:
      fcntl.flock(int(sys.argv[2]), fcntl.LOCK_EX | fcntl.LOCK_NB)
  except BlockingIOError:
      sys.exit(1)' "$@"
  """

  @release """
  #!/bin/sh
  echo "release $*" >>"$CALLS"
  [ "$1" = build ] && echo digest-1
  [ "$1" = digest ] && echo digest-2
  exit 0
  """

  @step """
  #!/bin/sh
  echo "step $(basename "$0") $LAGRANGE_PRODUCT $LAGRANGE_RELEASE_DIR $LAGRANGE_DEPLOY_HELD" >>"$CALLS"
  exit "${STEP_STATUS:-0}"
  """

  @after_build """
  #!/bin/sh
  echo "after $(basename "$0") $AS_USER $PWD $LAGRANGE_PRODUCT $LAGRANGE_RELEASE_DIR" >>"$CALLS"
  exit "${STEP_STATUS:-0}"
  """

  setup %{tmp_dir: dir} do
    stubs = Path.join(dir, "stubs")
    File.mkdir_p!(stubs)
    stub(stubs, "flock", @flock)
    stub(stubs, "id", "#!/bin/sh\n[ \"$*\" = -u ] && echo 0 || echo 1001\n")

    stub(
      stubs,
      "as",
      "#!/bin/sh\n[ \"$1\" = -n ] && shift\nexport AS_USER=\"$1\"\nshift\nexec \"$@\"\n"
    )

    build = Path.join(dir, "build")
    bin = Path.join(build, "packages/lagrange_host/priv/bin")
    File.mkdir_p!(bin)

    for name <- ~w(deploy-lock.sh accounts.sh),
        do: File.cp!(Path.join(@bin, name), Path.join(bin, name))

    stub(bin, "release.sh", @release)

    installed = Path.join(dir, "installed/bin")
    File.mkdir_p!(installed)

    for name <- ~w(deploy.sh deploy-lock.sh accounts.sh),
        do: File.cp!(Path.join(@bin, name), Path.join(installed, name))

    stub(installed, "release.sh", @release)

    stub(
      build,
      "lock-step.sh",
      "#!/bin/sh\n. #{bin}/deploy-lock.sh\ndeploy_begin x || exit 1\necho \"locked $LAGRANGE_DEPLOY_HELD\" >>\"$CALLS\"\n"
    )

    stub(build, "after.sh", @after_build)
    stub(build, "first.sh", @step)
    stub(build, "second.sh", @step)
    git!(build, ["init", "-b", "main", "-q"])
    git!(build, ["add", "."])
    git!(build, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init))
    sha = git!(build, ["rev-parse", "HEAD"])

    root = Path.join(dir, "opt")
    previous = Path.join(root, "deployed/#{String.duplicate("a", 40)}")
    File.mkdir_p!(previous)
    File.ln_s!(previous, Path.join(root, "deployed/previous"))

    File.write!(
      Path.join(dir, "accounts.env"),
      "LAGRANGE_AS=#{stubs}/as\nLAGRANGE_BUILD_USER=builder\nLAGRANGE_CUTOVER_USER=cutover\n"
    )

    env = [
      {"PATH", stubs <> ":" <> System.get_env("PATH")},
      {"CALLS", Path.join(dir, "calls")},
      {"LAGRANGE_PRODUCT", "shop"},
      {"LAGRANGE_ROOT", root},
      {"LAGRANGE_BUILD_DIR", build},
      {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "deploy.lock")},
      {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "deploys.log")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "deploy.outcome")},
      {"SUDO_USER", "max"}
    ]

    {:ok,
     env: env,
     dir: dir,
     build: build,
     sha: sha,
     previous: previous,
     bin: bin,
     installed: installed}
  end

  defp stub(dir, name, body) do
    File.write!(Path.join(dir, name), body)
    File.chmod!(Path.join(dir, name), 0o755)
  end

  defp steps(ctx, names),
    do: Enum.map_join(names, "\n", fn name -> "before_cutover #{Path.join(ctx.build, name)}" end)

  defp host(ctx, args, steps, extra \\ []) do
    env = [{"LAGRANGE_DEPLOY_STEPS", steps} | extra] ++ ctx.env

    System.cmd("bash", [Path.join(ctx.installed, "deploy.sh") | args],
      env: env,
      stderr_to_stdout: true
    )
  end

  defp calls(ctx),
    do: ctx.dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  @tag scenario: "deployment/FR-273/S1"
  test "declared steps run in order after the build and before the activate", ctx do
    {out, 0} = host(ctx, ["--host", ctx.sha], steps(ctx, ~w(first.sh second.sh)))
    release = Path.join(ctx.dir, "opt/releases/#{ctx.sha}")

    first = "step first.sh shop #{release} #{ctx.sha}"
    second = "step second.sh shop #{release} #{ctx.sha}"

    assert ["release build " <> _, ^first, ^second, "release activate " <> _] = calls(ctx),
           out
  end

  @tag scenario: "deployment/FR-273/S1"
  test "a rollback runs the steps for the release it switches back to", ctx do
    {out, 0} = host(ctx, ["--rollback"], steps(ctx, ~w(first.sh)))
    sha = Path.basename(ctx.previous)

    assert ["step first.sh shop #{ctx.previous} #{sha}", "release rollback"] == calls(ctx), out
  end

  @tag scenario: "deployment/FR-273/S2"
  test "a failing step stops the deploy before the activate", ctx do
    {out, 1} =
      host(ctx, ["--host", ctx.sha], steps(ctx, ~w(first.sh second.sh)), [{"STEP_STATUS", "1"}])

    assert out =~ "the before_cutover step #{Path.join(ctx.build, "first.sh")} exited 1"
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "release activate"))
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "step second.sh"))
    assert ctx.dir |> Path.join("deploys.log") |> File.read!() =~ "failed"
  end

  @tag scenario: "deployment/FR-273/S2"
  test "a failing step stops the rollback before the switch", ctx do
    {_out, 1} = host(ctx, ["--rollback"], steps(ctx, ~w(first.sh)), [{"STEP_STATUS", "1"}])
    refute "release rollback" in calls(ctx)
  end

  @tag scenario: "deployment/FR-274/S1"
  test "an after-build step runs as the build account in the checkout before the cutover steps",
       ctx do
    steps = "after_build #{Path.join(ctx.build, "after.sh")}\n" <> steps(ctx, ~w(first.sh))
    {out, 0} = host(ctx, ["--host", ctx.sha], steps)
    release = Path.join(ctx.dir, "opt/releases/#{ctx.sha}")
    built = "after after.sh builder #{ctx.build} shop #{release}"
    first = "step first.sh shop #{release} #{ctx.sha}"

    digest = "release digest #{release}"
    activate = "release activate #{ctx.sha} digest-2"

    assert ["release build " <> _, ^built, ^digest, ^first, ^activate] = calls(ctx), out
    assert out =~ "digest: digest-2"
  end

  @tag scenario: "deployment/FR-274/S2"
  test "a failing after-build step stops the deploy before the activate", ctx do
    steps = "after_build #{Path.join(ctx.build, "after.sh")}"
    {out, 1} = host(ctx, ["--host", ctx.sha], steps, [{"STEP_STATUS", "1"}])

    assert out =~ "the after_build step #{Path.join(ctx.build, "after.sh")} exited 1"
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "release activate"))
  end

  @tag scenario: "deployment/FR-273/S3"
  test "a step takes the lock the deploy holds", ctx do
    {out, 0} = host(ctx, ["--host", ctx.sha], steps(ctx, ~w(lock-step.sh)))
    assert "locked #{ctx.sha}" in calls(ctx), out

    assert ctx.dir
           |> Path.join("deploys.log")
           |> File.read!()
           |> String.split("\n", trim: true)
           |> length() == 1
  end

  @tag scenario: "deployment/FR-273/S3"
  test "the same script outside a deploy is refused while one holds the lock", ctx do
    lock = Path.join(ctx.dir, "deploy.lock")
    File.write!(lock, "#{ctx.sha} 2026-11-09T00:00:00Z\n")
    env = [{"LAGRANGE_DEPLOY_HELD", ctx.sha} | ctx.env]
    script = Path.join(ctx.build, "lock-step.sh")

    holder =
      Port.open({:spawn_executable, System.find_executable("bash")}, [
        :binary,
        :exit_status,
        env: Enum.map(ctx.env, fn {k, v} -> {to_charlist(k), to_charlist(v)} end),
        args: ["-c", "exec 9>>#{lock}; flock -n 9 || exit 9; echo held; read -r _"]
      ])

    assert_receive {^holder, {:data, "held\n"}}, 30_000
    {out, 0} = System.cmd(script, [], env: env, stderr_to_stdout: true)
    assert "locked #{ctx.sha}" in calls(ctx), out

    {out, 1} =
      System.cmd(script, [],
        env: [{"LAGRANGE_DEPLOY_HELD", "other"} | ctx.env],
        stderr_to_stdout: true
      )

    assert out =~ "no deploy of other holds the lock"
    {out, 1} = System.cmd(script, [], env: ctx.env, stderr_to_stdout: true)
    assert out =~ "another deploy is running: #{ctx.sha}"
    Port.close(holder)

    {out, 1} = System.cmd(script, [], env: env, stderr_to_stdout: true)
    assert out =~ "no deploy of #{ctx.sha} holds the lock"
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
