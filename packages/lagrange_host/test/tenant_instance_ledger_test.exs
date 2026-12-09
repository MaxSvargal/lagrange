defmodule LagrangeHost.TenantInstanceLedgerTest do
  @moduledoc "`deployment/FR-2304/S4`, `deployment/FR-2238`: an instance converges only on its host's row and serves on that row's ports."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles LagrangeHost.package_roles()
  @tenants [
    %{"name" => "demo", "index" => 0, "domains" => ["demo.example"]},
    %{"name" => "shop", "index" => 1, "domains" => ["shop.example"]},
    %{
      "name" => "shopstage",
      "index" => 3,
      "release" => "shop",
      "domains" => ["stage.shop.example"]
    }
  ]
  @instance %{
    "lagrange_product" => "shopstage",
    "lagrange_release_name" => "shop",
    "lagrange_instance_release" => "shop",
    "lagrange_products" => [%{"name" => "shopstage"}],
    "lagrange_host" => "box"
  }

  defp allocation(tenants \\ @tenants) do
    {:ok, rows} = LagrangeHost.Allocation.rows(tenants)
    rows
  end

  defp ledger(tenants \\ @tenants) do
    %{
      "host" => "box",
      "contract" => contract(),
      "tenants" => Map.new(allocation(tenants), &{&1["name"], Map.delete(&1, "name")})
    }
  end

  defp contract do
    {manifest, _} = Code.eval_file(Path.join(@roles, "roles.exs"))
    Map.fetch!(manifest.vars, "lagrange_host_contract")
  end

  defp ledger_tasks(root) do
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
    site = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])["site.yml"]
    [play | _] = YamlElixir.read_from_string!(site)

    Enum.filter(
      play["pre_tasks"],
      &(get_in(&1, ["ansible.builtin.include_role", "tasks_from"]) == "host_ledger")
    )
  end

  defp play(root, vars, tasks) do
    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([%{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{version} ansible-playbook -i localhost, -c local play.yml),
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", @roles},
        {"LAGRANGE_PRODUCT", nil}
      ]
    )
  end

  defp converge(root, ledger) do
    path = Path.join(root, "host.json")
    File.write!(path, JSON.encode!(ledger))

    vars =
      Map.merge(@instance, %{
        "lagrange_host_contract" => contract(),
        "lagrange_host_ledger" => path
      })

    play(root, vars, ledger_tasks(root))
  end

  defp ports(root, vars) do
    File.write!(Path.join(root, "vars.json"), JSON.encode!(vars))

    files =
      for(role <- ~w(host_context platform), do: Path.join([@roles, role, "defaults/main.yml"])) ++
        [Path.join(root, "vars.json")]

    slots = "{{ lagrange_slot_table.a.port_base }} {{ lagrange_slot_table.b.port_base }}"

    {out, status} =
      play(
        root,
        %{},
        Enum.map(files, &%{"ansible.builtin.include_vars" => %{"file" => &1}}) ++
          [%{"ansible.builtin.debug" => %{"msg" => "PORTS #{slots} {{ lagrange_epmd_port }}"}}]
      )

    assert status == 0, out
    [_, ports] = Regex.run(~r/PORTS ([\d ]+\d)/, out)
    ports
  end

  describe "deployment/FR-2304/S4: the host's ledger holds the instance's row for its release" do
    @describetag scenario: "deployment/FR-2304/S4"

    test "a row of the instance's release passes", %{tmp_dir: root} do
      {out, status} = converge(root, ledger())
      assert status == 0, out
    end

    test "a ledger without the row names the host repo's converge", %{tmp_dir: root} do
      {out, status} = converge(root, ledger(Enum.take(@tenants, 2)))
      refute status == 0
      assert out =~ "has no row for shopstage"
    end

    test "a row of another release, or of none, stops the converge naming both", %{tmp_dir: root} do
      for row <- [
            Map.put(List.last(@tenants), "release", "other"),
            Map.delete(List.last(@tenants), "release")
          ] do
        {out, status} = converge(root, ledger(Enum.take(@tenants, 2) ++ [row]))
        refute status == 0, out
        assert out =~ "shopstage"
        assert out =~ "release shop"
      end
    end
  end

  describe "deployment/FR-2238/S1: an instance serves on its own row's ports" do
    @describetag scenario: "deployment/FR-2238/S1"

    test "a tenant's instance takes its ledger row's ports", %{tmp_dir: root} do
      held = %{"lagrange_host_ledger_held" => ledger()}
      assert ports(root, Map.merge(@instance, held)) == "4600 4700 4375"
    end

    test "a host repo's instance takes its allocated row's ports, and production keeps its own",
         %{tmp_dir: root} do
      host = %{"lagrange_host_allocation" => allocation(), "lagrange_release_name" => "shop"}

      assert ports(root, Map.put(host, "lagrange_product", "shopstage")) == "4600 4700 4375"
      assert ports(root, Map.put(host, "lagrange_product", "demo")) == "4000 4100 4369"
    end
  end
end
