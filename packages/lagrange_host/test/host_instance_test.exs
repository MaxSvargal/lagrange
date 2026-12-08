defmodule LagrangeHost.HostInstanceTest do
  @moduledoc "`deployment/FR-2213`, `deployment/FR-2214/S2`: a second instance of a product is a tenant row naming its release."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @inventory """
  all:
    hosts:
      box:
        ansible_host: 192.0.2.10
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """
  @production """
  lagrange_host_name: box
  lagrange_tenants:
    - name: axonn
      index: 0
      domains: [axonn.io]
  """
  @staging """
    - name: axonnstage
      index: 2
      release: axonn
      domains: [stage.axonn.io]
  """

  @host_half "#!/bin/sh\necho \"host half $LAGRANGE_PRODUCT $LAGRANGE_RELEASE\"\n"
  @ssh "#!/bin/sh\nexec sh -c \"$2\"\n"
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

  setup %{tmp_dir: dir} do
    %{root: product(Path.join(dir, "product"), @production <> @staging)}
  end

  defp product(root, tenants) do
    write(root, "ops/host.exs", inspect(%{release: "axonn"}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/ansible/inventory/group_vars/all/products.yml", tenants)
    git = &System.cmd("git", &1, cd: root, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(~w(-c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m x))
    root
  end

  defp write(root, path, text) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp converge(root, argv) do
    test = self()
    Mix.Task.reenable("host.converge")

    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          Mix.Tasks.Host.Converge.run(["--dry-run" | argv],
            tools: fn _, _ -> :ok end,
            lagrange_checkout: root,
            runner: fn _exe, args, opts ->
              send(test, {:converge, args, opts[:env]})
              {"", 0}
            end,
            dirs: [LagrangeHost.package_roles()]
          )
        end)
      end)

    assert_received {:converge, args, env}
    {out, args, Map.new(env)}
  end

  defp deploy(root, argv) do
    Mix.Task.reenable("host.deploy")

    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Host.Deploy.run(["--dry-run" | argv]) end) end)
  end

  defp neutral(line, root),
    do: line |> String.replace(root, "ROOT") |> String.replace(~r/\b[0-9a-f]{40}\b/, "SHA")

  defp plan(out), do: for(line <- String.split(out, "\n"), line =~ ~r/^plan command /, do: line)

  defp extra_vars(args),
    do:
      for(
        [flag, value] <- Enum.chunk_every(args, 2, 1),
        flag == "-e",
        not String.starts_with?(value, ~s({"lagrange_source")),
        do: value
      )

  describe "deployment/FR-2213/S1: a staging instance is named for its row" do
    @describetag scenario: "deployment/FR-2213/S1"

    test "the converge names the instance and serves on its row's port", %{root: root} do
      {out, args, env} = converge(root, ["--instance", "axonnstage"])

      vars = extra_vars(args)
      assert "lagrange_product=axonnstage" in vars
      assert "lagrange_release_name=axonn" in vars
      assert "lagrange_phx_host_default=stage.axonn.io" in vars
      assert env["LAGRANGE_PRODUCT"] == "axonnstage"
      assert out =~ ~r/^plan note instance axonnstage of release axonn serves on port 4400$/m
    end

    test "the deploy names the instance's paths and accounts and none of production's", %{
      root: root
    } do
      out = deploy(root, ["--instance", "axonnstage"])
      commands = Enum.join(plan(out), "\n")

      assert commands =~ "LAGRANGE_PRODUCT=axonnstage"
      assert commands =~ "LAGRANGE_RELEASE=axonn"
      assert commands =~ "axonnstage-deploy"
      assert commands =~ "/usr/local/lib/lagrange/axonnstage/bin/deploy.sh"
      assert commands =~ "/usr/local/bin/axonnstage-status"

      refute commands =~
               ~r{/opt/axonn/|/etc/axonn/|/lagrange/axonn/|LAGRANGE_PRODUCT=axonn\b|axonn-deploy}

      assert out =~ ~r{^plan note the live commit goes to refs/deployed/box\.axonnstage$}m
    end

    test "the product's own deploy script and the host scripts run from the instance's build", %{
      root: root
    } do
      write(root, "ops/host/deploy.sh", "#!/bin/sh\n")
      commands = root |> deploy(["--instance", "axonnstage"]) |> plan() |> Enum.join("\n")
      assert commands =~ "sudo -n /opt/axonnstage/build/ops/host/deploy.sh --host"

      config = LagrangeHost.instance!(LagrangeHost.load(root), root, "axonnstage")
      health = Enum.join(LagrangeHost.host_command(config, :health), " ")
      assert health =~ "LAGRANGE_PRODUCT=axonnstage /opt/axonnstage/build/"
      refute Enum.join(plan(deploy(root, ["--instance", "axonnstage"])), "\n") =~ "/opt/axonn/"
    end
  end

  describe "deployment/FR-2213/S2: production without the switch is unchanged" do
    @describetag scenario: "deployment/FR-2213/S2"

    test "commands and extra vars equal those of the inventory without the row", %{
      root: root,
      tmp_dir: dir
    } do
      alone = product(Path.join(dir, "alone"), @production)

      {_out, with_row, with_env} = converge(root, [])
      {_out, without_row, without_env} = converge(alone, [])

      assert extra_vars(with_row) == extra_vars(without_row)
      assert with_env["LAGRANGE_PRODUCT"] == without_env["LAGRANGE_PRODUCT"]

      deployed = root |> deploy([]) |> plan() |> Enum.map(&neutral(&1, root))
      alone_deployed = alone |> deploy([]) |> plan() |> Enum.map(&neutral(&1, alone))
      assert deployed == alone_deployed
      assert Enum.join(deployed) =~ "LAGRANGE_PRODUCT=axonn "
    end
  end

  describe "deployment/FR-2213/S3: a switch naming no instance is refused" do
    @describetag scenario: "deployment/FR-2213/S3"

    test "an unknown row and the production row are refused naming the instances", %{root: root} do
      for name <- ["axonnqa", "axonn"] do
        error = assert_raise Mix.Error, fn -> deploy(root, ["--instance", name]) end
        assert error.message =~ "--instance #{name}"
        assert error.message =~ "axonnstage"
      end
    end

    test "a row of another release is refused", %{tmp_dir: dir} do
      root =
        product(
          Path.join(dir, "other"),
          @production <> String.replace(@staging, "release: axonn", "release: reelsberry")
        )

      error = assert_raise Mix.Error, fn -> deploy(root, ["--instance", "axonnstage"]) end
      assert error.message =~ "--instance axonnstage"
    end
  end

  describe "deployment/FR-2214/S2: the edge accepts an instance of the route-writing product" do
    @describetag scenario: "deployment/FR-2214/S2"

    test "an instance row naming the runtime-routes part passes and a row with no release is refused",
         %{tmp_dir: dir} do
      roles = Path.join(dir, "routes/priv/ansible/roles")

      write(
        roles,
        "roles.exs",
        ~s([extension: Shop.Routes, edge: %{exclusive: true, runtime_routes: %{server: "srv0"}}])
      )

      rows = [
        %{"name" => "axonn", "index" => 0, "domains" => ["axonn.io"]},
        %{
          "name" => "axonnstage",
          "index" => 2,
          "release" => "axonn",
          "domains" => ["stage.axonn.io"],
          "extensions" => ["Shop.Routes"]
        },
        %{"name" => "other", "index" => 3, "domains" => ["other.example"]}
      ]

      assert :ok = LagrangeHost.Edge.check(rows, %{})

      assert :ok =
               LagrangeHost.Edge.namespace("axonnstage", "axonn", [Shop.Routes], [roles], rows)

      assert {:error, message} =
               LagrangeHost.Edge.namespace("other", "axonn", [Shop.Routes], [roles], rows)

      assert message =~ "the release is other"
    end
  end

  describe "deployment/FR-2213/S1: the push converges the instance it deploys" do
    @describetag scenario: "deployment/FR-2213/S1"

    test "deploy.sh --push hands --instance to its converge and the release to the host half", %{
      tmp_dir: dir
    } do
      repo = Path.join(dir, "shop")

      write(
        repo,
        "mix.exs",
        "defmodule Shop.MixProject, do: (use Mix.Project; def project, do: [app: :shop])\n"
      )

      write(repo, "packages/lagrange_host/priv/bin/deploy.sh", @host_half)
      File.chmod!(Path.join(repo, "packages/lagrange_host/priv/bin/deploy.sh"), 0o755)
      git = &System.cmd("git", &1, cd: repo, stderr_to_stdout: true)
      {_, 0} = git.(["init", "-b", "main", "-q"])
      {_, 0} = git.(["add", "."])
      {_, 0} = git.(~w(-c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m x))

      bin = Path.join(dir, "bin")
      argv = Path.join(dir, "mix.argv")

      for {name, body} <- [
            ssh: @ssh,
            sudo: @sudo,
            "lagrange-as": @lagrange_as,
            mix: "#!/bin/sh\necho \"$*\" >>#{argv}\n"
          ] do
        write(bin, "#{name}", body)
        File.chmod!(Path.join(bin, "#{name}"), 0o755)
      end

      write(dir, "accounts.env", "LAGRANGE_BUILD_USER=builder\nLAGRANGE_AS=#{bin}/lagrange-as\n")

      env =
        for(
          var <- ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
          do: {var, nil}
        ) ++
          [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"LAGRANGE_PRODUCT", "axonnstage"},
            {"LAGRANGE_RELEASE", "axonn"},
            {"LAGRANGE_PUSH_TAGS", "runtime"},
            {"LAGRANGE_HOST", "box"},
            {"LAGRANGE_PRODUCT_ROOT", repo},
            {"LAGRANGE_BUILD_DIR", Path.join(dir, "build")},
            {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")}
          ]

      {out, status} =
        System.cmd("bash", [Path.join(LagrangeHost.priv(), "bin/deploy.sh"), "--push", "op@host"],
          cd: repo,
          env: env,
          stderr_to_stdout: true
        )

      assert status == 0, out

      assert File.read!(argv) =~
               "host.converge --host box --instance axonnstage -- --tags runtime"

      assert out =~ "host half axonnstage axonn"
    end
  end
end
