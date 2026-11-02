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

  defp site(root) do
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
    site = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])["site.yml"]
    [play | _] = YamlElixir.read_from_string!(site)
    play
  end

  defp from(tasks, names) do
    Enum.filter(tasks, &(get_in(&1, ["ansible.builtin.include_role", "tasks_from"]) in names))
  end

  defp converge(root, vars, opts) do
    etc = Path.join(root, "etc")

    for marked <- opts[:marked] || [] do
      File.mkdir_p!(Path.join(etc, marked))
      File.write!(Path.join([etc, marked, "production-host"]), "")
    end

    ledger = Path.join(root, "host.json")
    if opts[:ledger], do: File.write!(ledger, JSON.encode!(opts[:ledger]))
    tasks = opts[:tasks] || from(site(root)["pre_tasks"], ~w(host_ledger foreign_products))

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
          tasks: tasks
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    System.cmd(
      "uvx",
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml"] ++ (opts[:args] || []),
      cd: root,
      stderr_to_stdout: true,
      env:
        [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"LAGRANGE_PRODUCT", nil}
        ] ++ (opts[:env] || [])
    )
  end

  defp systemd_stubs(root, held) do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "systemd-run"), """
    #!/bin/sh
    echo "systemd-run $*" >> #{root}/calls
    exit #{if held, do: 1, else: 0}
    """)

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    echo "systemctl $*" >> #{root}/calls
    [ "$1" = show ] && echo demo
    exit 0
    """)

    for stub <- ~w(systemd-run systemctl), do: File.chmod!(Path.join(bin, stub), 0o755)
    [{"PATH", bin <> ":" <> System.get_env("PATH")}]
  end

  defp calls(root) do
    case File.read(Path.join(root, "calls")) do
      {:ok, text} -> text
      {:error, :enoent} -> ""
    end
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

  describe "the converge lock" do
    defp lock(root), do: from(site(root)["pre_tasks"], ~w(converge_lock))

    test "a free lock is taken for the product and expires by itself", %{tmp_dir: root} do
      passed(root, owner(), tasks: lock(root), env: systemd_stubs(root, false))
      assert calls(root) =~ "--unit=lagrange-converge --description=demo --collect sleep 7200"
    end

    test "a held lock names the holder at once and reports no change", %{tmp_dir: root} do
      out = refused(root, guest(), tasks: lock(root), env: systemd_stubs(root, true))
      assert out =~ "demo is converging this host"
      assert out =~ "changed=0"
    end

    test "a drift check neither takes nor reads the lock", %{tmp_dir: root} do
      opts = [tasks: lock(root), env: systemd_stubs(root, true), args: ["--check"]]
      passed(root, owner(), opts)
      assert calls(root) == ""
    end

    test "a product with neither variable takes no lock", %{tmp_dir: root} do
      vars = %{"lagrange_product" => "demo", "lagrange_products" => [%{"name" => "demo"}]}
      passed(root, vars, tasks: lock(root), env: systemd_stubs(root, true))
      assert calls(root) == ""
    end

    test "a role that fails gives the lock back", %{tmp_dir: root} do
      [roles] = site(root)["tasks"]
      failing = %{"name" => "A role fails", "ansible.builtin.fail" => %{"msg" => "stops here"}}
      tasks = [Map.put(roles, "block", [failing | Enum.take(roles["block"], -2)])]

      assert refused(root, owner(), tasks: tasks, env: systemd_stubs(root, false)) =~ "stops here"
      assert calls(root) =~ "systemctl stop lagrange-converge"
    end

    test "roles that finish hold the lock through the post-tasks", %{tmp_dir: root} do
      [roles] = site(root)["tasks"]
      tasks = [Map.put(roles, "block", Enum.take(roles["block"], -2))]

      passed(root, owner(), tasks: tasks, env: systemd_stubs(root, false))
      refute calls(root) =~ "stop"
    end
  end

  describe "the ledger an owner writes" do
    defp writer do
      path = Path.join(LagrangeHost.package_roles(), "platform/tasks/host_ledger_write.yml")
      [task] = YamlElixir.read_from_file!(path)
      Map.update!(task, "ansible.builtin.copy", &Map.drop(&1, ~w(owner group)))
    end

    defp with_filters(root) do
      plugins = Path.join(LagrangeHost.package_roles(), "platform/filter_plugins")
      [{"ANSIBLE_FILTER_PLUGINS", plugins} | systemd_stubs(root, false)]
    end

    defp write_vars(extra) do
      owner(
        Map.merge(
          %{
            "lagrange_host_contract" => 1,
            "lagrange_host_db_connections" => 22,
            "lagrange_host_guests" => [@shop]
          },
          extra
        )
      )
      |> Map.put("lagrange_host_products", [%{"name" => "demo", "slots" => @owner_slots}])
    end

    test "it holds only the design's fields, and the guest it names passes", %{tmp_dir: root} do
      passed(root, write_vars(%{}), tasks: [writer()], env: with_filters(root))

      assert JSON.decode!(File.read!(Path.join(root, "host.json"))) == @ledger
      passed(root, guest(), marked: ~w(demo shop))
    end

    test "an owner with no guest writes none", %{tmp_dir: root} do
      vars = write_vars(%{"lagrange_host_guests" => []})
      passed(root, vars, tasks: [writer()], env: with_filters(root))
      refute File.exists?(Path.join(root, "host.json"))
    end

    test "it is the last post-task, and the lock's release follows it", %{tmp_dir: root} do
      [post] = site(root)["post_tasks"]

      assert get_in(List.last(post["block"]), ["ansible.builtin.include_role", "tasks_from"]) ==
               "host_ledger_write"

      assert from(post["always"], ~w(converge_lock_release)) != []
    end
  end
end
