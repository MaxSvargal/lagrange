defmodule LagrangeHost.HostCohostTest do
  @moduledoc "`deployment/FR-202`, `deployment/FR-206`: what an owner and a guest refuse before any change, on a machine they share."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @slots %{
    "a" => %{"port_base" => 4200, "dist_port" => 4570},
    "b" => %{"port_base" => 4300, "dist_port" => 4670}
  }
  @owner_slots %{
    "a" => %{"port_base" => 4000, "dist_port" => 4370},
    "b" => %{"port_base" => 4100, "dist_port" => 4470}
  }
  @shop %{"name" => "shop", "slots" => @slots, "epmd_port" => 4371}
  @ledger %{
    "owner" => "demo",
    "contract" => 1,
    "products" => %{
      "demo" => %{"slots" => @owner_slots, "epmd_port" => 4369, "db_connections" => 22},
      "shop" => %{"slots" => @slots, "epmd_port" => 4371, "db_connections" => 22}
    }
  }

  defp pre_tasks(root) do
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
    site = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])["site.yml"]
    [play | _] = YamlElixir.read_from_string!(site)

    Enum.filter(
      play["pre_tasks"],
      &(get_in(&1, ["ansible.builtin.include_role", "tasks_from"]) in ~w(host_ledger foreign_products))
    )
  end

  defp converge(root, vars, opts) do
    etc = Path.join(root, "etc")

    for marked <- opts[:marked] || [] do
      File.mkdir_p!(Path.join(etc, marked))
      File.write!(Path.join([etc, marked, "production-host"]), "")
    end

    ledger = Path.join(root, "host.json")
    if opts[:ledger], do: File.write!(ledger, JSON.encode!(opts[:ledger]))

    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars:
            Map.merge(
              %{
                "lagrange_release_name" => vars["lagrange_product"],
                "lagrange_host_ledger" => ledger,
                "lagrange_marker_root" => etc,
                "lagrange_host_marker" => Path.join(etc, "lagrange/production-host")
              },
              vars
            ),
          tasks: pre_tasks(root)
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    System.cmd(
      "uvx",
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml"],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"LAGRANGE_PRODUCT", nil}
      ]
    )
  end

  defp guest(extra \\ %{}) do
    Map.merge(
      %{
        "lagrange_product" => "shop",
        "lagrange_host_owner" => "demo",
        "lagrange_products" => [@shop]
      },
      extra
    )
  end

  defp owner(extra \\ %{}) do
    Map.merge(
      %{
        "lagrange_product" => "demo",
        "lagrange_products" => [%{"name" => "demo", "slots" => @owner_slots}],
        "lagrange_host_guests" => [@shop]
      },
      extra
    )
  end

  defp refused(root, vars, opts \\ []) do
    {out, status} = converge(root, vars, opts)
    assert status != 0, out
    out
  end

  defp passed(root, vars, opts) do
    {out, status} = converge(root, vars, opts)
    assert status == 0, out
    out
  end

  describe "deployment/FR-202/S3" do
    @describetag scenario: "deployment/FR-202/S3"

    @tag subject: "deployment/FR-202/S3"
    test "a guest with no ledger names the owner's converge", %{tmp_dir: root} do
      assert refused(root, guest()) =~ "converge the owner demo"
    end
  end

  describe "deployment/FR-202/S4" do
    @describetag scenario: "deployment/FR-202/S4"

    @tag subject: "deployment/FR-202/S4"
    test "a guest whose row is absent names the missing row", %{tmp_dir: root} do
      ledger = update_in(@ledger["products"], &Map.delete(&1, "shop"))
      assert refused(root, guest(), ledger: ledger) =~ "no row for shop"
    end

    @tag subject: "deployment/FR-202/S4"
    test "a guest with other slots names both", %{tmp_dir: root} do
      other = put_in(@shop["slots"]["a"]["port_base"], 4800)
      out = refused(root, guest(%{"lagrange_products" => [other]}), ledger: @ledger)
      assert out =~ "shop's slots here"
      assert out =~ "4800"
      assert out =~ "4200"
    end

    @tag subject: "deployment/FR-202/S4"
    test "a guest with another port mapper names both", %{tmp_dir: root} do
      other = Map.put(@shop, "epmd_port", 4373)
      out = refused(root, guest(%{"lagrange_products" => [other]}), ledger: @ledger)
      assert out =~ "epmd_port here is 4373"
      assert out =~ "holds 4371"
    end

    @tag subject: "deployment/FR-202/S4"
    test "a guest naming another owner names both", %{tmp_dir: root} do
      out = refused(root, guest(%{"lagrange_host_owner" => "other"}), ledger: @ledger)
      assert out =~ "the owner other"
      assert out =~ "names demo"
    end

    @tag subject: "deployment/FR-202/S4"
    test "a guest that fits passes with the owner marker counted from the ledger", %{
      tmp_dir: root
    } do
      passed(root, guest(), ledger: @ledger, marked: ~w(demo shop))
    end
  end

  describe "deployment/FR-202/S5" do
    @describetag scenario: "deployment/FR-202/S5"

    @tag subject: "deployment/FR-202/S5"
    test "a second owner names the first", %{tmp_dir: root} do
      vars =
        owner(%{
          "lagrange_product" => "shop",
          "lagrange_products" => [@shop],
          "lagrange_host_guests" => [
            %{"name" => "third", "slots" => @owner_slots, "epmd_port" => 4373}
          ]
        })

      assert refused(root, vars, ledger: @ledger) =~ "names demo as this host's owner"
    end
  end

  describe "deployment/FR-202/S6" do
    @describetag scenario: "deployment/FR-202/S6"

    @tag subject: "deployment/FR-202/S6"
    test "an owner retiring itself names the guest it still holds", %{tmp_dir: root} do
      out =
        refused(root, owner(%{"lagrange_products_removed" => ["demo"]}), ledger: @ledger)

      assert out =~ "demo owns this host and shop is its guest"
    end

    @tag subject: "deployment/FR-202/S6"
    test "an inventory with neither variable retiring the owner names the guest", %{tmp_dir: root} do
      vars = %{
        "lagrange_product" => "next",
        "lagrange_products" => [%{"name" => "next"}],
        "lagrange_products_removed" => ["demo"]
      }

      assert refused(root, vars, ledger: @ledger, marked: ~w(demo shop)) =~ "shop is its guest"
    end
  end

  describe "deployment/FR-202/S7" do
    @describetag scenario: "deployment/FR-202/S7"

    @tag subject: "deployment/FR-202/S7"
    test "a guest stops on a marker neither its inventory nor the ledger names", %{tmp_dir: root} do
      out = refused(root, guest(), ledger: @ledger, marked: ~w(demo shop ghost))
      assert out =~ "this host carries ghost"
      refute out =~ "this host carries demo"
    end
  end

  describe "deployment/FR-202/S9" do
    @describetag scenario: "deployment/FR-202/S9"

    @tag subject: "deployment/FR-202/S9"
    test "an owner without the guest row stops though the ledger holds it", %{tmp_dir: root} do
      vars = owner(%{"lagrange_host_guests" => []})

      assert refused(root, vars, ledger: @ledger, marked: ~w(demo shop)) =~
               "this host carries shop"
    end

    @tag subject: "deployment/FR-202/S9"
    test "an owner listing the guest passes, counting only its inventory", %{tmp_dir: root} do
      passed(root, owner(), ledger: @ledger, marked: ~w(demo shop))
    end
  end

  describe "deployment/FR-202/S10" do
    @describetag scenario: "deployment/FR-202/S10"

    @tag subject: "deployment/FR-202/S10"
    test "a guest naming a removal names the owner's inventory", %{tmp_dir: root} do
      out = refused(root, guest(%{"lagrange_products_removed" => ["ghost"]}), ledger: @ledger)
      assert out =~ "a guest removes nothing"
      assert out =~ "the owner's inventory (demo's)"
    end
  end

  describe "deployment/FR-206/S10" do
    @describetag scenario: "deployment/FR-206/S10"

    @tag subject: "deployment/FR-206/S10"
    test "a guest's row on a ledger port names both claimants", %{tmp_dir: root} do
      ledger =
        put_in(
          @ledger["products"]["demo"]["slots"]["a"]["port_base"],
          @slots["a"]["port_base"] + 3
        )

      assert refused(root, guest(), ledger: ledger) =~ "shop and demo both claim port 4203"
    end
  end

  test "both variables at once are refused", %{tmp_dir: root} do
    assert refused(root, guest(%{"lagrange_host_guests" => [@shop]})) =~
             "owns the host or is its guest"
  end
end
