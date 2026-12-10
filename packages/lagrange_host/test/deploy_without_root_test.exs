defmodule LagrangeHost.DeployWithoutRootTest do
  @moduledoc "A deployer deploys without root (`deployment/FR-1499`, `FR-1500`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.join(LagrangeHost.priv(), "bin")
  @roles LagrangeHost.package_roles()
  @installed "/usr/local/lib/lagrange/demo/bin"

  @sudo """
  #!/bin/sh
  [ "$1" = -n ] && shift
  if [ "$1" = -l ]; then
  \t[ "$STUB_USER" = root ]
  \texit
  fi
  target=root
  if [ "$1" = -u ]; then
  \ttarget="$2"
  \tshift 2
  fi
  if [ "$target" = root ] && [ "$STUB_USER" != root ]; then
  \tif grep -qxF "$STUB_USER $*" "$GRANTS"; then
  \t\techo "granted $STUB_USER $*" >>"$CALLS"
  \t\texit 0
  \tfi
  \techo "root $STUB_USER $*" >>"$CALLS.root"
  \techo "sudo: a password is required" >&2
  \texit 1
  fi
  if [ "$STUB_USER" != root ] && ! grep -qxF "$STUB_USER -> $target" "$GRANTS"; then
  \techo "sudo: $STUB_USER may not run as $target" >&2
  \texit 1
  fi
  export SUDO_USER="$STUB_USER" STUB_USER="$target"
  exec "$@"
  """

  @as """
  #!/bin/sh
  [ "$1" = -n ] && shift
  account="$1"
  shift
  if [ "$STUB_USER" != "$account" ] && [ "$STUB_USER" != root ]; then
  \texec sudo -n -u "$account" "$0" "$account" "$@"
  fi
  export STUB_USER="$account"
  exec "$@"
  """

  @id """
  #!/bin/sh
  if [ "$1" = -u ]; then
  \t[ "$STUB_USER" = root ] && echo 0 || echo 1001
  else
  \techo "$STUB_USER"
  fi
  """

  @installed_release """
  #!/bin/sh
  echo "installed release $* as $STUB_USER" >>"$CALLS"
  case "$1" in
  activate) ln -sfn "$LAGRANGE_ROOT/releases/$2" "$LAGRANGE_ROOT/deployed/current" ;;
  rollback) ln -sfn "$(readlink "$LAGRANGE_ROOT/deployed/previous")" "$LAGRANGE_ROOT/deployed/current" ;;
  esac
  """

  @checkout_release """
  #!/bin/sh
  echo "checkout release $* as $STUB_USER" >>"$CALLS"
  [ "$1" = build ] && echo digest-1
  exit 0
  """

  @step """
  #!/bin/sh
  sudo -n /usr/bin/systemctl restart demo-extra.service || exit 1
  echo "step $0 as $STUB_USER" >>"$CALLS"
  echo "host bin $LAGRANGE_HOST_BIN" >>"$CALLS"
  """

  @grants """
  op -> demo-ci
  op -> demo-deploy
  demo-deploy -> demo-ci
  demo-deploy /usr/bin/systemctl restart demo-extra.service
  """

  setup %{tmp_dir: dir} do
    stubs = Path.join(dir, "stubs")

    for {name, body} <- [
          sudo: @sudo,
          as: @as,
          id: @id,
          ssh: "#!/bin/sh\nexec sh -c \"$2\"\n",
          flock: "#!/bin/sh\nexit 0\n",
          mix: "#!/bin/sh\necho \"mix $* as $STUB_USER\" >>\"$CALLS\"\n"
        ],
        do: stub(stubs, "#{name}", body)

    lib = Path.join(dir, "lib/bin")

    for name <- ~w(deploy.sh deploy-lock.sh accounts.sh),
        do: stub(lib, name, File.read!(Path.join(@bin, name)))

    stub(lib, "release.sh", @installed_release)
    File.write!(Path.join(lib, "REVISION"), "unknown\n")
    stub(Path.join(dir, "lib/steps/steps"), "extra.sh", @step)

    product = Path.join(dir, "product")
    File.write!(Path.join(mkdir(product), "mix.exs"), "")
    File.write!(Path.join(mkdir(Path.join(product, "ops")), "host.exs"), "%{release: \"demo\"}")
    checkout_bin = Path.join(product, "packages/lagrange_host/priv/bin")
    stub(checkout_bin, "release.sh", @checkout_release)

    stub(
      checkout_bin,
      "deploy.sh",
      "#!/bin/sh\necho \"checkout deploy.sh as $STUB_USER\" >>\"$CALLS\"\n"
    )

    stub(Path.join(product, "steps"), "extra.sh", @step)
    git!(product, ["init", "-b", "main", "-q"])
    git!(product, ["add", "."])
    git!(product, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init))

    root = Path.join(dir, "opt")
    previous = Path.join(mkdir(Path.join(root, "deployed")), String.duplicate("a", 40))
    File.mkdir_p!(previous)
    File.ln_s!(previous, Path.join(root, "deployed/previous"))
    mkdir(Path.join(dir, "build"))
    File.write!(Path.join(dir, "grants"), @grants)

    File.write!(Path.join(dir, "accounts.env"), """
    LAGRANGE_BUILD_USER=demo-ci
    LAGRANGE_CUTOVER_USER=demo-deploy
    LAGRANGE_AS=#{stubs}/as
    """)

    env =
      for(
        var <- ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH SUDO_USER LAGRANGE_PUSH_TAGS),
        do: {var, nil}
      ) ++
        [
          {"PATH", stubs <> ":" <> System.get_env("PATH")},
          {"CALLS", Path.join(dir, "calls")},
          {"GRANTS", Path.join(dir, "grants")},
          {"STUB_USER", "op"},
          {"LAGRANGE_PRODUCT", "demo"},
          {"LAGRANGE_PRODUCT_ROOT", product},
          {"LAGRANGE_BUILD_DIR", Path.join(dir, "build")},
          {"LAGRANGE_ROOT", root},
          {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
          {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "state/deploy.lock")},
          {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "state/deploys.log")},
          {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "state/deploy.outcome")},
          {"LAGRANGE_HOST_BIN", lib}
        ]

    {:ok, dir: dir, env: env, product: product, lib: lib, root: root, previous: previous}
  end

  defp push(ctx, extra \\ []) do
    System.cmd("bash", [Path.join(@bin, "deploy.sh"), "--push", "op@host"],
      cd: ctx.product,
      env: ctx.env ++ extra,
      stderr_to_stdout: true
    )
  end

  defp calls(ctx), do: read_lines(Path.join(ctx.dir, "calls"))
  defp root_calls(ctx), do: read_lines(Path.join(ctx.dir, "calls.root"))
  defp log(ctx), do: read_lines(Path.join(ctx.dir, "state/deploys.log"))

  defp read_lines(path) do
    case File.read(path) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp head(ctx), do: git!(ctx.product, ["rev-parse", "HEAD"])

  @tag scenario: "deployment/FR-1499/S1"
  test "a deployer without root builds, cuts over and is named in deploys.log", ctx do
    {out, status} = push(ctx)
    sha = head(ctx)

    assert status == 0, out
    assert root_calls(ctx) == [], out
    assert "mix deps.get --only prod as demo-ci" in calls(ctx), out
    assert "checkout release build #{sha} as demo-ci" in calls(ctx), out
    assert "installed release activate #{sha} digest-1 as demo-deploy" in calls(ctx), out
    assert File.read_link!(Path.join(ctx.root, "deployed/current")) =~ sha
    assert [line] = log(ctx)
    assert [^sha, "op", _start, _end, "ok"] = String.split(line, " ")
  end

  test "a push while another deploy holds the lock leaves the build checkout untouched", ctx do
    stub(Path.join(ctx.dir, "stubs"), "flock", "#!/bin/sh\nexit 1\n")
    File.mkdir_p!(Path.join(ctx.dir, "state"))
    File.write!(Path.join(ctx.dir, "state/deploy.lock"), "#{String.duplicate("b", 40)} earlier\n")

    {out, status} = push(ctx)

    assert status != 0, out
    assert out =~ "another deploy is running: #{String.duplicate("b", 40)} since earlier"
    refute File.exists?(Path.join(ctx.dir, "build/.git")), out
    assert calls(ctx) == [], out
  end

  @tag scenario: "deployment/FR-1499/S2"
  test "a deployer rolls back under the lock with no root call", ctx do
    config = LagrangeHost.load(ctx.product)
    argv = LagrangeHost.host_command(config, :rollback, ctx.product)

    assert ["sudo", "-n", "-u", "demo-deploy" | _] = argv
    assert List.last(argv) == "--rollback"
    assert Enum.at(argv, -2) == "#{@installed}/deploy.sh"

    script =
      Enum.map_join(argv, " ", fn word ->
        "'" <> String.replace(word, @installed, ctx.lib) <> "'"
      end)

    {out, status} = System.cmd("sh", ["-c", script], env: ctx.env, stderr_to_stdout: true)
    sha = Path.basename(ctx.previous)

    assert status == 0, out
    assert root_calls(ctx) == [], out
    assert calls(ctx) == ["installed release rollback as demo-deploy"], out
    assert File.read_link!(Path.join(ctx.root, "deployed/current")) == ctx.previous
    assert [line] = log(ctx)
    assert [^sha, "op", _start, _end, "rollback"] = String.split(line, " ")
  end

  @tag scenario: "deployment/FR-1499/S3"
  test "the push skips a converge it has no root for and deploys", ctx do
    {out, status} = push(ctx, [{"LAGRANGE_PUSH_TAGS", "runtime"}, {"LAGRANGE_HOST", "box"}])

    assert status == 0, out
    assert out =~ "not converged"
    assert out =~ "the host admin converges them"
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "mix host.converge"))
    assert "installed release activate #{head(ctx)} digest-1 as demo-deploy" in calls(ctx), out
  end

  @tag scenario: "deployment/FR-1500/S1"
  test "the cutover runs the installed scripts and the checkout ones only as the build account",
       ctx do
    {out, 0} = push(ctx)

    checkout = Enum.filter(calls(ctx), &String.starts_with?(&1, "checkout "))
    assert checkout != [], out
    assert Enum.all?(checkout, &String.ends_with?(&1, " as demo-ci")), out
    assert Enum.any?(calls(ctx), &String.starts_with?(&1, "installed release activate")), out
  end

  @tag scenario: "deployment/FR-1500/S1"
  test "the push says when the installed scripts are another framework revision", ctx do
    framework = Path.join(ctx.product, "deps/lagrange")
    File.write!(Path.join(mkdir(framework), "README"), "")
    git!(framework, ["init", "-b", "main", "-q"])
    git!(framework, ["add", "."])
    git!(framework, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init))
    rev = git!(framework, ["rev-parse", "HEAD"])

    File.write!(
      Path.join(ctx.product, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "https://example.invalid/lagrange.git", "#{rev}", []},\n}\n)
    )

    File.write!(Path.join(ctx.product, ".gitignore"), "/deps/\n")
    git!(ctx.product, ["add", "."])
    git!(ctx.product, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm pin))

    {out, 0} = push(ctx)

    assert out =~ "the host's deploy scripts are lagrange unknown and the checkout pins #{rev}"
    assert out =~ "the host admin's converge installs the new ones"
  end

  @tag scenario: "deployment/FR-1500/S2"
  test "a before_cutover step runs installed, as the cutover account, with its granted unit operation",
       ctx do
    steps = "before_cutover #{Path.join(ctx.dir, "build/steps/extra.sh")}"
    {out, status} = push(ctx, [{"LAGRANGE_DEPLOY_STEPS", steps}])
    installed = Path.join(ctx.dir, "lib/steps/steps/extra.sh")

    assert status == 0, out
    assert root_calls(ctx) == [], out
    assert "granted demo-deploy /usr/bin/systemctl restart demo-extra.service" in calls(ctx), out
    assert "step #{installed} as demo-deploy" in calls(ctx), out
    assert "host bin #{Path.join(ctx.dir, "lib/bin")}" in calls(ctx), out
  end

  @tag scenario: "deployment/FR-1500/S2"
  test "a manifest's root_ops reach the generated playbook", %{tmp_dir: dir} do
    File.write!(Path.join(mkdir(Path.join(dir, "app/ops")), "host.exs"), "%{release: \"demo\"}")

    File.write!(Path.join(mkdir(Path.join(dir, "app/ops/ansible/inventory")), "hosts.yml"), """
    all:
      hosts:
        box:
          ansible_host: 10.0.0.1
      children:
        platform:
          hosts:
            box:
    """)

    File.write!(
      Path.join(mkdir(Path.join(dir, "app/ops/ansible/roles")), "roles.exs"),
      ~s|%{deploy: [before_cutover: ["ops/extra.sh"], root_ops: ["restart demo-extra.service"], root_steps: ["ops/extra-root.sh"]]}|
    )

    root = Path.join(dir, "app")
    files = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [], [@roles])

    assert files["group_vars/all/extensions.yml"] =~
             ~s|lagrange_cutover_root_ops: ["restart demo-extra.service"]|

    assert files["group_vars/all/extensions.yml"] =~
             ~s|lagrange_cutover_root_steps: ["ops/extra-root.sh"]|
  end

  @tag :local_play
  @tag scenario: "deployment/FR-1500/S2"
  test "converge grants the cutover account the step's declared unit operation", %{tmp_dir: dir} do
    dest = Path.join(dir, "sudoers")

    {out, status} =
      System.cmd(
        Path.join(@bin, "render.sh"),
        [
          Path.join(@roles, "accounts/templates/cutover.sudoers.j2"),
          dest,
          "@#{@roles}/accounts/defaults/main.yml",
          "lagrange_product=demo",
          ~s|{"lagrange_cutover_root_ops": ["restart demo-extra.service"], "lagrange_cutover_root_steps": ["deps/x/priv/bin/switch.sh"]}|
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    rule = File.read!(dest)
    assert rule =~ "/usr/bin/systemctl restart demo-extra.service"
    assert rule =~ "demo-deploy ALL=(demo-ci) NOPASSWD: ALL"

    assert rule =~
             "demo-deploy ALL=(root) NOPASSWD: /usr/local/lib/lagrange/demo/steps/deps/x/priv/bin/switch.sh\n"
  end

  defp mkdir(path) do
    File.mkdir_p!(path)
    path
  end

  defp stub(dir, name, body) do
    path = Path.join(mkdir(dir), name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
