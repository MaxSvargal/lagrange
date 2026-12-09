defmodule LagrangeHost.TenantInstanceTest do
  @moduledoc "`deployment/FR-2233`: a tenant product runs an instance on its host by the host's row."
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
  lagrange_host: owner
  lagrange_products:
    - {name: shop, epmd_port: 4371}
  """
  @staging "lagrange_instances: [shopstage]\n"

  setup %{tmp_dir: dir} do
    %{root: product(Path.join(dir, "product"), @production <> @staging)}
  end

  defp product(root, products) do
    write(root, "ops/host.exs", inspect(%{release: "shop"}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/ansible/inventory/group_vars/all/products.yml", products)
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

  describe "deployment/FR-2233/S1: a tenant's instance acts on the instance alone" do
    @describetag scenario: "deployment/FR-2233/S1"

    test "the converge names the instance as the only product and leaves the port to the ledger",
         %{root: root} do
      {out, args, env} = converge(root, ["--instance", "shopstage"])

      vars = extra_vars(args)
      assert "lagrange_product=shopstage" in vars
      assert "lagrange_release_name=shop" in vars
      assert "lagrange_instance_release=shop" in vars
      assert ~s({"lagrange_products":[{"name":"shopstage"}]}) in vars
      refute Enum.any?(vars, &String.starts_with?(&1, "lagrange_phx_host_default="))
      assert env["LAGRANGE_PRODUCT"] == "shopstage"

      assert out =~
               ~r/^plan note instance shopstage of release shop serves on its row in the host's ledger$/m
    end

    test "the deploy names the instance's paths and accounts and none of production's", %{
      root: root
    } do
      commands = root |> deploy(["--instance", "shopstage"]) |> plan() |> Enum.join("\n")

      assert commands =~ "LAGRANGE_PRODUCT=shopstage"
      assert commands =~ "LAGRANGE_RELEASE=shop"
      assert commands =~ "/usr/local/lib/lagrange/shopstage/bin/deploy.sh"
      refute commands =~ ~r{/opt/shop/|/lagrange/shop/|LAGRANGE_PRODUCT=shop\b|shop-deploy}
    end
  end

  describe "deployment/FR-2233/S2: the tenant's production without the switch is unchanged" do
    @describetag scenario: "deployment/FR-2233/S2"

    test "commands and extra vars equal those of the inventory without lagrange_instances", %{
      root: root,
      tmp_dir: dir
    } do
      alone = product(Path.join(dir, "alone"), @production)

      {_out, with_list, with_env} = converge(root, [])
      {_out, without_list, without_env} = converge(alone, [])

      assert extra_vars(with_list) == extra_vars(without_list)
      assert with_env["LAGRANGE_PRODUCT"] == without_env["LAGRANGE_PRODUCT"]

      deployed = root |> deploy([]) |> plan() |> Enum.map(&neutral(&1, root))
      alone_deployed = alone |> deploy([]) |> plan() |> Enum.map(&neutral(&1, alone))
      assert deployed == alone_deployed
    end
  end

  describe "deployment/FR-2233/S3: a tenant's switch naming no instance is refused" do
    @describetag scenario: "deployment/FR-2233/S3"

    test "an undeclared name and the production name are refused naming the instances", %{
      root: root
    } do
      for name <- ["shopqa", "shop"] do
        error = assert_raise Mix.Error, fn -> deploy(root, ["--instance", name]) end
        assert error.message =~ "--instance #{name}"
        assert error.message =~ "shopstage"
      end
    end
  end
end
