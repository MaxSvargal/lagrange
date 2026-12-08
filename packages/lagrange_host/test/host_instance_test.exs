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
end
