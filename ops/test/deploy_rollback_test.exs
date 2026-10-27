defmodule Ops.DeployRollbackTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @deploy Path.expand("../host/deploy.sh", __DIR__)
  @package_bin Path.expand("../../packages/lagrange_host/priv/bin", __DIR__)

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
    build_bin = Path.join(dir, "build/packages/lagrange_host/priv/bin")
    deployed = Path.join(dir, "deployed")
    File.mkdir_p!(bin)
    File.mkdir_p!(build_bin)
    File.mkdir_p!(deployed)

    for file <- ["deploy-lock.sh", "accounts.sh"],
        do: File.cp!(Path.join(@package_bin, file), Path.join(build_bin, file))

    script(bin, "flock", @flock)
    script(bin, "id", "#!/bin/sh\necho 0\n")

    script(bin, "axonn-as", """
    #!/bin/sh
    echo "as $*" >>#{dir}/calls
    shift
    shift
    exec "$@"
    """)

    script(build_bin, "release.sh", """
    #!/bin/sh
    echo "release.sh $*" >>#{dir}/calls
    [ -L #{deployed}/previous ] || { echo 'no previous release recorded' >&2; exit 1; }
    """)

    File.write!(Path.join(dir, "accounts.env"), "AXONN_CUTOVER_USER=cutover\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"AXONN_BUILD_DIR", Path.join(dir, "build")},
      {"AXONN_AS_PATH", Path.join(bin, "axonn-as")},
      {"AXONN_DEPLOYED", deployed},
      {"AXONN_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"AXONN_DEPLOY_LOCK", Path.join(dir, "run/deploy.lock")},
      {"AXONN_DEPLOY_LOG", Path.join(dir, "log/deploys.log")},
      {"AXONN_DEPLOY_OUTCOME", Path.join(dir, "run/deploy.outcome")},
      {"SUDO_USER", "max"}
    ]

    {:ok, env: env, dir: dir, deployed: deployed}
  end

  defp script(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp rollback(ctx),
    do: System.cmd("bash", [@deploy, "--rollback"], env: ctx.env, stderr_to_stdout: true)

  describe "deployment/FR-082: a rollback is one command" do
    test "S1: it switches to the previous release as the cutover account and records it", ctx do
      File.ln_s!("abc123", Path.join(ctx.deployed, "previous"))

      assert {_, 0} = rollback(ctx)

      assert File.read!(Path.join(ctx.dir, "calls")) =~ "as -n cutover"
      assert File.read!(Path.join(ctx.dir, "calls")) =~ "release.sh rollback"

      assert File.read!(Path.join(ctx.dir, "log/deploys.log")) =~
               ~r/^abc123 max \S+ \S+ rollback$/
    end

    test "with no previous release it refuses and records the failure", ctx do
      assert {out, 1} = rollback(ctx)
      assert out =~ "no previous release"
      assert File.read!(Path.join(ctx.dir, "log/deploys.log")) =~ ~r/^none max \S+ \S+ failed$/
    end
  end
end
