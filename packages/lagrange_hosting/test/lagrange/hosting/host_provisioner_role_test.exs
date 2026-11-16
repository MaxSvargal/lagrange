defmodule Lagrange.Hosting.HostProvisionerRoleTest do
  @moduledoc "`deployment/FR-199`: the provisioner role the name table holds is the one a host renders."
  # Sync: cwd, app_env -- the task reads the product from the working directory and app env
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Product.Names
  alias LagrangeHost.Playbook

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role_defaults Path.expand(
                   "../../../priv/ansible/roles/sandbox_databases/defaults/main.yml",
                   __DIR__
                 )
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @line "LAGRANGE_TENANT_DB_USERNAME="

  defmodule Declaring do
    @moduledoc false
    use Lagrange.Product, otp_app: :shop

    identity do
      name("Shop")
      currency(:usd)
    end

    names do
      provisioner_role("shop_provisioner")
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defmodule Silent do
    @moduledoc false
    use Lagrange.Product, otp_app: :shop

    identity do
      name("Shop")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defp generate(root, product, manifest \\ nil) do
    put(root, "ops/host.exs", inspect(%{release: "shop"}))
    if manifest, do: put(root, "ops/ansible/roles/roles.exs", manifest)
    with_config(:lagrange_kernel, product: product)
    Mix.Task.reenable("lagrange.host.playbook")
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Host.Playbook.run([]) end)
    root |> LagrangeHost.load() |> Playbook.dir(root)
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp rendered(dir, host_vars \\ "") do
    put(dir, "probe/defaults/main.yml", File.read!(@role_defaults))

    put(dir, "probe/tasks/main.yml", """
    - ansible.builtin.debug:
        msg: "#{@line}{{ lagrange_provisioner_role }}"
    """)

    put(dir, "probe.yml", """
    - hosts: all
      gather_facts: false
      roles:
        - probe
    """)

    put(dir, "hosts.ini", "localhost ansible_connection=local #{host_vars}\n")
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, 0} =
      LagrangeHost.LocalPlay.cmd(
        [
          "--from",
          "ansible-core==#{version}",
          "ansible-playbook",
          "-i",
          "hosts.ini",
          "probe.yml"
        ],
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"ANSIBLE_ROLES_PATH", dir}]
      )

    out
  end

  describe "deployment/FR-199/S1" do
    @describetag scenario: "deployment/FR-199/S1"

    @tag subject: "deployment/FR-199/S1"
    test "a declared role renders with no host variable", %{tmp_dir: root} do
      assert rendered(generate(root, Declaring)) =~ @line <> "shop_provisioner"
    end
  end

  describe "deployment/FR-199/S2" do
    @describetag scenario: "deployment/FR-199/S2"

    @tag subject: "deployment/FR-199/S2"
    test "a product declaring nothing keeps the default", %{tmp_dir: root} do
      assert rendered(generate(root, Silent)) =~ @line <> "lagrange_provisioner"

      assert Names.derive(:shop).provisioner_role ==
               YamlElixir.read_from_file!(@role_defaults)["lagrange_provisioner_role"]
    end

    @tag subject: "deployment/FR-199/S2/no-hosting-no-variable"
    test "the table turns on no variable a registered manifest leaves out", %{tmp_dir: root} do
      put(root, "ops/host.exs", inspect(%{release: "shop"}))

      vars =
        root
        |> LagrangeHost.load()
        |> Playbook.derive(root, [], Playbook.package_dirs(), [], [], %{
          "lagrange_provisioner_role" => "shop_provisioner"
        })
        |> Map.fetch!("group_vars/all/extensions.yml")

      refute vars =~ "lagrange_provisioner_role"
    end
  end

  describe "deployment/FR-199/S3" do
    @describetag scenario: "deployment/FR-199/S3"

    @tag subject: "deployment/FR-199/S3"
    test "a product's own manifest writes one key, and the table's value stands", %{tmp_dir: root} do
      manifest = ~s|%{vars: %{"lagrange_provisioner_role" => "from_the_manifest"}}|
      dir = generate(root, Declaring, manifest)
      vars = File.read!(Path.join(dir, "group_vars/all/extensions.yml"))

      assert [_] = Regex.scan(~r/^lagrange_provisioner_role:/m, vars)
      assert rendered(dir) =~ @line <> "shop_provisioner"
    end

    @tag subject: "deployment/FR-199/S3/a-host-variable-outranks-the-table"
    test "a host variable still outranks the table", %{tmp_dir: root} do
      out = root |> generate(Declaring) |> rendered("lagrange_provisioner_role=from_the_host")

      assert out =~ @line <> "from_the_host"
    end
  end
end
