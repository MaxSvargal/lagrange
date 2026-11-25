defmodule LagrangeHost.HostDeployTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "deployment/FR-081/S2: the workstation keeps the deploy's output" do
    test "a failing deploy leaves its whole output in a log named by time and commit", %{
      tmp_dir: dir
    } do
      script = Path.join(dir, "deploy.sh")
      File.write!(script, "#!/bin/sh\necho building\necho 'boom' >&2\nexit 3\n")
      File.chmod!(script, 0o755)

      log = LagrangeHost.Deploy.log_path("abc123", ~U[2026-10-27 09:08:07Z], dir)
      assert log == Path.join(dir, "deploys/20261027T090807Z-abc123.log")

      ExUnit.CaptureIO.capture_io(fn ->
        assert 3 = LagrangeHost.Deploy.tee(script, ["--push", "max@h"], log)
      end)

      assert File.read!(log) == "building\nboom\n"
    end

    test "a guest's deploy hands its product name to the script", %{tmp_dir: dir} do
      script = Path.join(dir, "deploy.sh")
      File.write!(script, "#!/bin/sh\necho \"product $LAGRANGE_PRODUCT\"\n")
      File.chmod!(script, 0o755)
      log = Path.join(dir, "deploy.log")

      ExUnit.CaptureIO.capture_io(fn ->
        assert 0 = LagrangeHost.Deploy.tee(script, [], log, env: [{"LAGRANGE_PRODUCT", "shop"}])
      end)

      assert File.read!(log) == "product shop\n"
    end
  end

  describe "deployment/FR-098/S3: the default push builds without the framework origin" do
    @deploy Path.join(LagrangeHost.priv(), "bin/deploy.sh")
    @host_half "#!/bin/sh\necho \"host half $*\"\necho \"steps [$LAGRANGE_DEPLOY_STEPS]\"\n"
    @ssh "#!/bin/sh\nexec env -u LAGRANGE_DEPLOY_STEPS sh -c \"$2\"\n"
    @sudo """
    #!/bin/sh
    [ "$1" = -n ] && shift
    [ "$1" = -l ] && exit 0
    [ "$1" = -u ] && shift 2
    if [ "$1" = install ]; then
    \tfor last; do :; done
    \texec mkdir -p "$last"
    fi
    exec "$@"
    """
    @lagrange_as "#!/bin/sh\n[ \"$1\" = -n ] && shift\nshift\nexec \"$@\"\n"

    test "a git-pinned framework is seeded at the locked revision and deps.get fetches nothing",
         %{tmp_dir: dir} do
      origin = Path.join(dir, "origin.git")
      framework = Path.join(dir, "framework")
      host_half(framework)
      commit!(framework)
      rev = git!(framework, ["rev-parse", "HEAD"])
      git!(dir, ["clone", "-q", "--bare", framework, origin])

      product = Path.join(dir, "product")

      mix_project!(
        product,
        "{:lagrange, git: #{inspect(origin)}, ref: #{inspect(rev)}, " <>
          "manager: :make, app: false, compile: false}"
      )

      File.write!(Path.join(product, ".gitignore"), "/deps/\n/_build/\n")

      {out, 0} =
        System.cmd("mix", ["deps.get"], cd: product, env: mix_env(), stderr_to_stdout: true)

      assert File.read!(Path.join(product, "mix.lock")) =~ rev, out
      commit!(product)
      File.rm_rf!(origin)

      {out, status} = push(dir, product)

      assert status == 0, out
      assert out =~ "host half --host #{git!(product, ["rev-parse", "HEAD"])}"
      seeded = Path.join(dir, "build/deps/lagrange")
      assert git!(seeded, ["rev-parse", "HEAD"]) == rev
      assert git!(seeded, ["config", "remote.origin.url"]) == origin
    end

    test "a product with no framework git pin builds from its own tree as before", %{tmp_dir: dir} do
      product = Path.join(dir, "product")
      mix_project!(product, "")
      host_half(product)
      commit!(product)

      {out, status} = push(dir, product)

      assert status == 0, out
      assert out =~ "host half --host #{git!(product, ["rev-parse", "HEAD"])}"
      refute File.exists?(Path.join(dir, "build/deps/lagrange"))
    end
  end

  describe "deployment/FR-267: the push converges the runtime roles before it sends anything" do
    setup %{tmp_dir: dir} do
      product = Path.join(dir, "product")
      mix_project!(product, "")
      host_half(product)
      commit!(product)

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)

      File.write!(Path.join(bin, "mix"), """
      #!/bin/sh
      echo "mix $*"
      [ "$1" = host.converge ] && exit "${CONVERGE_STATUS:-0}"
      exit 0
      """)

      File.chmod!(Path.join(bin, "mix"), 0o755)
      {:ok, product: product}
    end

    @tag scenario: "deployment/FR-267/S2"
    test "the runtime roles converge on the named host before the push", ctx do
      tags = [{"LAGRANGE_PUSH_TAGS", "runtime"}, {"LAGRANGE_HOST", "box"}]
      {out, status} = push(ctx.tmp_dir, ctx.product, tags)

      assert status == 0, out
      assert out =~ "mix host.converge --host box -- --tags runtime"
      [before_push, _] = String.split(out, "deploy: sending")
      assert before_push =~ "mix host.converge"
    end

    @tag scenario: ["deployment/FR-267/S2", "deployment/FR-077/S2"]
    test "a failed converge stops the deploy before anything is sent", ctx do
      tags = [
        {"CONVERGE_STATUS", "2"},
        {"LAGRANGE_PUSH_TAGS", "runtime"},
        {"LAGRANGE_HOST", "box"}
      ]

      {out, status} = push(ctx.tmp_dir, ctx.product, tags)

      assert status == 1
      assert out =~ "the host roles did not converge"
      refute out =~ "deploy: sending"
      refute File.exists?(Path.join(ctx.tmp_dir, "build"))
    end

    @tag scenario: "deployment/FR-267/S3"
    test "the push tags a product names converge in place of runtime", ctx do
      tags = [{"LAGRANGE_PUSH_TAGS", "browser,toolchain"}, {"LAGRANGE_HOST", "box"}]
      {out, 0} = push(ctx.tmp_dir, ctx.product, tags)

      assert out =~ "mix host.converge --host box -- --tags browser,toolchain"
      refute out =~ "--tags runtime"
    end
  end

  describe "deployment/FR-273: the push hands the deploy steps to the host half" do
    @tag scenario: "deployment/FR-273/S1"
    test "the steps reach the host half whole, quotes and newlines kept", %{tmp_dir: dir} do
      product = Path.join(dir, "product")
      mix_project!(product, "")
      host_half(product)
      commit!(product)
      steps = "before_cutover /opt/shop/build/it's.sh\nbefore_cutover /opt/shop/build/b.sh"

      {out, 0} = push(dir, product, [{"LAGRANGE_DEPLOY_STEPS", steps}])

      assert out =~ "steps [#{steps}]"
    end
  end

  defp mix_project!(dir, deps) do
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Shop.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0", deps: [#{deps}]]
    end
    """)
  end

  defp host_half(repo) do
    script = Path.join(repo, "packages/lagrange_host/priv/bin/deploy.sh")
    File.mkdir_p!(Path.dirname(script))
    File.write!(script, @host_half)
    File.chmod!(script, 0o755)
  end

  defp push(dir, product, extra \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [ssh: @ssh, sudo: @sudo, "lagrange-as": @lagrange_as] do
      File.write!(Path.join(bin, "#{name}"), body)
      File.chmod!(Path.join(bin, "#{name}"), 0o755)
    end

    accounts = Path.join(dir, "accounts.env")
    File.write!(accounts, "LAGRANGE_BUILD_USER=builder\nLAGRANGE_AS=#{bin}/lagrange-as\n")

    env =
      mix_env() ++
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_PRODUCT", "shop"},
          {"LAGRANGE_PRODUCT_ROOT", product},
          {"LAGRANGE_BUILD_DIR", Path.join(dir, "build")},
          {"LAGRANGE_ACCOUNTS_ENV", accounts}
        ] ++ extra

    System.cmd("bash", [@deploy, "--push", "op@host"],
      cd: product,
      env: env,
      stderr_to_stdout: true
    )
  end

  defp mix_env do
    for var <- ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
        do: {var, nil}
  end

  defp commit!(repo) do
    File.mkdir_p!(repo)
    git!(repo, ["init", "-b", "main", "-q"])
    git!(repo, ["add", "."])
    git!(repo, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init))
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
