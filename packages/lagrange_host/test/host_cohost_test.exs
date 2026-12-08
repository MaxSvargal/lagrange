defmodule LagrangeHost.HostCohostTest do
  @moduledoc "`deployment/FR-202`, `deployment/FR-206`, `deployment/FR-230`, `deployment/FR-231`: what the host and a tenant refuse before any change, on a machine they share."
  use ExUnit.Case, async: true

  @moduletag :local_play

  use ExUnitProperties

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
  @owner_form_file Path.expand("fixtures/ledger/owner_form.json", __DIR__)
  @external_resource @owner_form_file
  @owner_form @owner_form_file |> File.read!() |> JSON.decode!()
  @tenants [
    %{"name" => "demo", "index" => 0, "domains" => ["demo.example"]},
    %{"name" => "shop", "index" => 1, "domains" => ["shop.example", "www.shop.example"]}
  ]
  @subuid "demo:200000:65536\nshop:265536:65536\n"
  @shop_at_2 [
    %{"name" => "demo", "index" => 0, "domains" => ["demo.example"]},
    %{"name" => "shop", "index" => 2, "domains" => ["shop.example"]}
  ]

  defp allocation(tenants \\ @tenants) do
    {:ok, rows} = LagrangeHost.Allocation.rows(tenants)
    rows
  end

  defp host_form(tenants \\ @tenants) do
    %{
      "host" => "box",
      "contract" => 2,
      "tenants" => Map.new(allocation(tenants), &{&1["name"], Map.delete(&1, "name")})
    }
  end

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

  defp contract do
    {manifest, _} = Code.eval_file(Path.join(LagrangeHost.package_roles(), "roles.exs"))
    Map.fetch!(manifest.vars, "lagrange_host_contract")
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
                "lagrange_host_contract" => contract(),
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

    LagrangeHost.LocalPlay.cmd(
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

  defp rendered(root, role, expression, vars) do
    src = Path.join(root, "rendered.j2")
    dest = Path.join(root, "rendered")
    File.write!(src, expression)

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          src,
          dest,
          "@" <> Path.join([LagrangeHost.package_roles(), role, "defaults/main.yml"]),
          JSON.encode!(Map.put(vars, "lagrange_release_name", vars["lagrange_product"]))
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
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

  defp tenant(extra \\ %{}) do
    Map.merge(%{"lagrange_product" => "shop", "lagrange_host" => "box"}, extra)
  end

  defp host(root, extra \\ %{}) do
    subuid = Path.join(root, "subuid")
    unless File.exists?(subuid), do: File.write!(subuid, @subuid)

    Map.merge(
      %{
        "lagrange_product" => "demo",
        "lagrange_host_name" => "box",
        "lagrange_host_allocation" => allocation(),
        "lagrange_host_subuid" => subuid
      },
      extra
    )
  end

  defp ledger_tasks(root), do: from(site(root)["pre_tasks"], ~w(host_ledger foreign_products))

  defp ledger(root), do: File.read!(Path.join(root, "host.json"))

  describe "deployment/FR-202/S3" do
    @describetag scenario: "deployment/FR-202/S3"

    @tag subject: "deployment/FR-202/S3"
    test "a tenant with no ledger names the host repo's converge", %{tmp_dir: root} do
      assert refused(root, tenant()) =~
               "host.json does not exist: converge the host repo that declares box first"
    end
  end

  describe "deployment/FR-202/S4" do
    @describetag scenario: "deployment/FR-202/S4"

    @tag subject: "deployment/FR-202/S4"
    test "a tenant whose row is absent names the missing row", %{tmp_dir: root} do
      ledger = update_in(host_form()["tenants"], &Map.delete(&1, "shop"))
      out = refused(root, tenant(), ledger: ledger)
      assert out =~ "has no row for shop: add shop to lagrange_tenants"
      assert out =~ "converge the host repo that declares box first"
    end

    @tag subject: "deployment/FR-202/S4"
    test "a tenant naming another host names both", %{tmp_dir: root} do
      out = refused(root, tenant(%{"lagrange_host" => "other"}), ledger: host_form())
      assert out =~ "this inventory names the host other"
      assert out =~ "host.json names box"
      assert out =~ "converge the host repo that declares other first"
    end
  end

  describe "deployment/FR-230/S2" do
    @describetag scenario: "deployment/FR-230/S2"

    @tag subject: "deployment/FR-230/S2"
    test "a tenant on an owner-form ledger names the host repo's converge", %{tmp_dir: root} do
      out = refused(root, tenant(), ledger: @owner_form)
      assert out =~ "host.json is in the owner form, written by demo"
      assert out =~ "converge the host repo that declares box first, which adopts it"
    end

    @tag subject: "deployment/FR-230/S2"
    test "a tenant the ledger holds passes, counting the host's other tenants", %{
      tmp_dir: root
    } do
      passed(root, tenant(), ledger: host_form(), marked: ~w(demo shop))
    end
  end

  describe "deployment/FR-202/S7" do
    @describetag scenario: "deployment/FR-202/S7"

    @tag subject: "deployment/FR-202/S7"
    test "a tenant stops on a marker neither its inventory nor the ledger names", %{
      tmp_dir: root
    } do
      out = refused(root, tenant(), ledger: host_form(), marked: ~w(demo shop ghost))
      assert out =~ "this host carries ghost"
      refute out =~ "this host carries demo"
    end
  end

  describe "deployment/FR-202/S10" do
    @describetag scenario: "deployment/FR-202/S10"

    @tag subject: "deployment/FR-202/S10"
    test "a tenant naming a removal names the host's declaration", %{tmp_dir: root} do
      out =
        refused(root, tenant(%{"lagrange_products_removed" => ["ghost"]}), ledger: host_form())

      assert out =~ "a tenant removes nothing: retire ghost in box's declaration"
    end
  end

  describe "deployment/FR-236/S7" do
    @describetag scenario: "deployment/FR-236/S7"

    defp hosting(ask_port) do
      %{"lagrange_hosting" => %{"contract" => %{"ask_port" => ask_port, "ask_path" => "/ask"}}}
    end

    defp holding(ask_port) do
      update_in(host_form()["tenants"]["demo"], fn row ->
        Map.merge(row, %{
          "extensions" => ["lagrange_hosting"],
          "contracts" => %{
            "lagrange_hosting" => hosting(ask_port)["lagrange_hosting"]["contract"]
          }
        })
      end)
    end

    @tag subject: "deployment/FR-236/S7"
    test "a tenant whose pin declares another ask port names the extension, the field and both",
         %{tmp_dir: root} do
      vars = tenant(%{"lagrange_product" => "demo", "lagrange_edge_parts" => hosting(4010)})
      out = refused(root, vars, ledger: holding(4009), marked: ~w(demo shop))

      assert out =~
               "demo's row in #{root}/host.json holds lagrange_hosting's ask_port 4009, " <>
                 "and this pin declares 4010"
    end

    @tag subject: "deployment/FR-236/S7"
    test "a tenant whose pin declares the held contract passes", %{tmp_dir: root} do
      vars = tenant(%{"lagrange_product" => "demo", "lagrange_edge_parts" => hosting(4009)})
      passed(root, vars, ledger: holding(4009), marked: ~w(demo shop))
    end

    @tag subject: "deployment/FR-236/S7"
    test "the host writes each part's contract into the row naming it", %{tmp_dir: root} do
      rows =
        Enum.map(
          allocation(),
          &if(&1["name"] == "demo", do: Map.put(&1, "extensions", ["lagrange_hosting"]), else: &1)
        )

      vars =
        host(root, %{"lagrange_host_allocation" => rows, "lagrange_edge_parts" => hosting(4009)})

      passed(root, vars, tasks: [writer()], env: with_filters(root))

      assert JSON.decode!(ledger(root))["tenants"] == holding(4009)["tenants"]
    end
  end

  describe "deployment/FR-237/S5" do
    @describetag scenario: "deployment/FR-237/S5"

    @tag subject: "deployment/FR-237/S5"
    test "the caddy group holds the release of the row naming the runtime-routes part only", %{
      tmp_dir: root
    } do
      hosting = Path.expand("../../lagrange_hosting/priv/ansible/roles", __DIR__)
      {:ok, parts} = LagrangeHost.Edge.parts([hosting])

      demo =
        &if(&1["name"] == "demo", do: Map.put(&1, "extensions", ["lagrange_hosting"]), else: &1)

      expression = "{{ lagrange_caddy_writers | join(' ') }}"

      vars =
        host(root, %{
          "lagrange_host_allocation" => Enum.map(allocation(), demo),
          "lagrange_edge_parts" => LagrangeHost.Edge.runtime(parts)
        })

      assert rendered(root, "platform", expression, vars) == "demo"

      assert rendered(
               root,
               "platform",
               expression,
               Map.put(vars, "lagrange_host_allocation", allocation())
             ) ==
               ""

      alone = %{
        "lagrange_product" => "demo",
        "lagrange_products" => [%{"name" => "demo"}, %{"name" => "shop"}]
      }

      assert rendered(root, "platform", expression, alone) == "demo shop"
    end
  end

  describe "deployment/FR-231/S1" do
    @describetag scenario: "deployment/FR-231/S1"

    @tag subject: "deployment/FR-231/S1"
    test "the live owner-form ledger is adopted with the numbers it held", %{tmp_dir: root} do
      tasks = ledger_tasks(root) ++ [writer()]
      passed(root, host(root), ledger: @owner_form, tasks: tasks, env: with_filters(root))

      adopted = JSON.decode!(ledger(root))
      assert adopted == host_form()

      for {name, held} <- @owner_form["products"] do
        assert Map.take(adopted["tenants"][name], ~w(slots epmd_port db_connections)) == held
      end
    end
  end

  describe "deployment/FR-231/S2" do
    @describetag scenario: "deployment/FR-231/S2"

    @tag subject: "deployment/FR-231/S2"
    test "a held row its index does not allocate names the tenant and both numbers", %{
      tmp_dir: root
    } do
      vars = host(root, %{"lagrange_host_allocation" => allocation(@shop_at_2)})
      out = refused(root, vars, ledger: @owner_form)

      assert out =~
               "shop holds slot a 4200/4570, slot b 4300/4670, epmd_port 4371, subid_start 265536 on this host"

      assert out =~
               "index 2 allocates slot a 4400/4770, slot b 4500/4870, epmd_port 4373, subid_start 331072"

      assert JSON.decode!(ledger(root)) == @owner_form
    end

    @tag subject: "deployment/FR-231/S2"
    test "a subordinate id line the allocation would move names it", %{tmp_dir: root} do
      File.write!(Path.join(root, "subuid"), "demo:200000:65536\nshop:300000:65536\n")
      out = refused(root, host(root), ledger: @owner_form)

      assert out =~
               "shop holds slot a 4200/4570, slot b 4300/4670, epmd_port 4371, subid_start 300000"

      assert out =~
               "index 1 allocates slot a 4200/4570, slot b 4300/4670, epmd_port 4371, subid_start 265536"
    end
  end

  describe "deployment/FR-228/S4" do
    @describetag scenario: "deployment/FR-228/S4"

    @tag subject: "deployment/FR-228/S4"
    test "a tenant the ledger holds at another index names both allocations", %{tmp_dir: root} do
      vars = host(root, %{"lagrange_host_allocation" => allocation(@shop_at_2)})
      out = refused(root, vars, ledger: host_form())

      assert out =~
               "shop holds index 1 in #{root}/host.json (slot a 4200/4570, slot b 4300/4670, epmd_port 4371, subid_start 265536)"

      assert out =~
               "the declaration gives index 2 (slot a 4400/4770, slot b 4500/4870, epmd_port 4373, subid_start 331072)"

      assert out =~ "retire shop first and declare it again to move it"
      assert JSON.decode!(ledger(root)) == host_form()
    end
  end

  describe "deployment/FR-270: a declared guest passes the converge guard" do
    defp guard(root), do: from(site(root)["pre_tasks"], ~w(foreign_products))

    @tag scenario: "deployment/FR-270/S1"
    test "a guest the inventory declares is counted as listed", %{tmp_dir: root} do
      passed(root, owner(), marked: ["shop"], tasks: guard(root), args: ["--check"])
    end

    @tag scenario: "deployment/FR-270/S2"
    test "a product the inventory does not name stops the converge", %{tmp_dir: root} do
      vars = Map.delete(owner(), "lagrange_host_guests")
      out = refused(root, vars, marked: ["shop"], tasks: guard(root), args: ["--check"])
      assert out =~ "this host carries shop, which this inventory neither lists nor removes"
    end
  end

  describe "deployment/FR-228/S3" do
    @describetag scenario: "deployment/FR-228/S3"

    @shop_alone Enum.filter(@tenants, &(&1["name"] == "shop"))

    @tag subject: "deployment/FR-228/S3"
    test "a held tenant the declaration drops without retiring it is named", %{tmp_dir: root} do
      vars = host(root, %{"lagrange_host_allocation" => allocation(@shop_alone)})
      out = refused(root, vars, ledger: @owner_form)

      assert out =~ "demo has a row in #{root}/host.json, and this declaration does not list it"
      assert out =~ "declare demo again, or retire it by adding demo to lagrange_products_removed"
      assert JSON.decode!(ledger(root)) == @owner_form
    end

    @tag subject: "deployment/FR-228/S3"
    test "a retired tenant's row goes and the other keeps its numbers", %{tmp_dir: root} do
      vars =
        host(root, %{
          "lagrange_product" => "shop",
          "lagrange_host_allocation" => allocation(@shop_alone),
          "lagrange_products_removed" => ["demo"]
        })

      tasks = ledger_tasks(root) ++ [writer()]
      passed(root, vars, ledger: host_form(), tasks: tasks, env: with_filters(root))

      assert JSON.decode!(ledger(root))["tenants"] == Map.take(host_form()["tenants"], ["shop"])
    end
  end

  describe "deployment/FR-202/S2" do
    @describetag scenario: "deployment/FR-202/S2"

    @tag subject: "deployment/FR-202/S2"
    test "a guest runs no task of the host's machine roles", %{tmp_dir: root} do
      tasks =
        for role <- ~w(base access firewall databases),
            do: %{"name" => role, "ansible.builtin.import_role" => %{"name" => role}}

      out = passed(root, guest(), tasks: tasks, args: ["--check"])

      assert [_, skipped] =
               Regex.run(~r/ok=0 +changed=0 +unreachable=0 +failed=0 +skipped=(\d+)/, out)

      assert String.to_integer(skipped) > 0
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest writes no sysctl, swap, zswap or shared memory drop-in", %{tmp_dir: root} do
      tasks =
        for file <- ~w(sysctl_dropins.yml machine_memory.yml),
            do: %{
              "ansible.builtin.include_role" => %{"name" => "confinement", "tasks_from" => file}
            }

      vars = %{
        "lagrange_uid" => "1001",
        "lagrange_pg_version" => "18",
        "lagrange_sysctl_dropins" => ["99-shop.conf", "60-shop-memory.conf"]
      }

      out = passed(root, guest(vars), tasks: tasks, args: ["--check"])

      assert [_, skipped] =
               Regex.run(
                 ~r/ok=#{length(tasks)} +changed=0 +unreachable=0 +failed=0 +skipped=(\d+)/,
                 out
               )

      assert String.to_integer(skipped) > 0
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest edits neither /etc/fstab, the visibility group nor the /proc mount",
         %{tmp_dir: root} do
      hidepid = %{
        "ansible.builtin.include_role" => %{
          "name" => "accounts",
          "tasks_from" => "proc_hidepid.yml"
        }
      }

      out = passed(root, guest(), tasks: [hidepid], args: ["--check"])

      for task <- [
            "Sudo members keep the full process view",
            "The /proc mount carries hidepid=invisible",
            "Remount /proc with hidepid"
          ] do
        assert out =~ ~r/TASK \[accounts : #{Regex.escape(task)}\] \**\nskipping:/, task
      end

      assert out =~ ~r/changed=0 +unreachable=0 +failed=0/
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest marks its own product and leaves the host-wide marker", %{tmp_dir: root} do
      marker = %{
        "ansible.builtin.include_role" => %{"name" => "platform", "tasks_from" => "marker.yml"}
      }

      out = passed(root, guest(), tasks: [marker], args: ["--check"])

      for task <- [
            "The host-wide marker directory",
            "The host has been converged, whichever products it serves"
          ] do
        refute out =~ "TASK [platform : #{task}]", task
      end

      assert out =~ ~r/TASK \[platform : The host has been converged\] \**\nchanged:/
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest writes no hardening drop-in into the machine's units", %{tmp_dir: root} do
      units = "{{ lagrange_hardening_dropins | map(attribute='unit') | join(' ') }}"

      assert rendered(root, "platform", units, guest()) == ""
      assert rendered(root, "platform", units, owner()) == "caddy pgbouncer postgresql@"
    end

    test "the host writes a slice for every allocated tenant, and a tenant its own", %{
      tmp_dir: root
    } do
      slices = "{{ lagrange_product_slices | join(' ') }}"

      assert rendered(root, "confinement", slices, host(root)) == "demo.slice shop.slice"
      assert rendered(root, "confinement", slices, owner()) == "demo.slice shop.slice"
      assert rendered(root, "confinement", slices, tenant()) == "shop.slice"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest's drift ping rides its own drift unit", %{tmp_dir: root} do
      units = "{{ lagrange_alert_scheduled_units | map(attribute='unit') | join(' ') }}"

      assert rendered(root, "alerting", units, guest()) == "shop-drift.service"
      assert rendered(root, "alerting", units, owner()) == "lagrange-drift.service"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest stamps Garage under its own name", %{tmp_dir: root} do
      stamps = "{{ lagrange_objects_stamp }} {{ lagrange_objects_rules_stamp }}"

      assert rendered(root, "objects", stamps, guest()) ==
               "/var/lib/garage/.provisioned-shop /var/lib/garage/.bucket-rules-shop"

      assert rendered(root, "objects", stamps, owner()) ==
               "/var/lib/garage/.provisioned /var/lib/garage/.bucket-rules"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest under another Garage installs, configures and starts none", %{tmp_dir: root} do
      out = passed(root, guest(garage(root, "v2.0.0")), tasks: [objects()], args: ["--check"])

      for task <- [
            "The Garage binary at the pinned version and digest",
            "Read-back, Garage is at the pinned version",
            "The garage service account",
            "The configuration, loopback only",
            "The unit",
            "Garage is enabled and running"
          ] do
        refute out =~ "TASK [objects : #{task}]", task
      end

      assert out =~ "NOTICE: garage v2.0.0 is installed by the host owner demo"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest on a host with no Garage names the owner to converge", %{tmp_dir: root} do
      vars = Map.put(garage(root, "v1.3.0"), "lagrange_garage_bin", Path.join(root, "absent"))
      out = refused(root, guest(vars), tasks: [objects()], args: ["--check"])

      assert out =~ "garage is not installed on this host; converge the host owner demo first"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a tenant names the host it was given, under another Garage and with none", %{
      tmp_dir: root
    } do
      out = passed(root, tenant(garage(root, "v2.0.0")), tasks: [objects()], args: ["--check"])
      assert out =~ "NOTICE: garage v2.0.0 is installed by the host box"

      vars = Map.put(garage(root, "v1.3.0"), "lagrange_garage_bin", Path.join(root, "absent"))
      out = refused(root, tenant(vars), tasks: [objects()], args: ["--check"])
      assert out =~ "garage is not installed on this host; converge the host box first"
    end
  end

  defp objects, do: %{"ansible.builtin.import_role" => %{"name" => "objects"}}

  defp garage(root, version) do
    bin = Path.join(root, "garage")
    File.write!(bin, "#!/bin/sh\necho 'garage #{version} [features: ...]'\n")
    File.chmod!(bin, 0o755)

    %{
      "lagrange_garage_bin" => bin,
      "lagrange_garage_version" => "v1.3.0",
      "lagrange_garage_sha256" => String.duplicate("0", 64),
      "lagrange_garage_home" => Path.join(root, "garage-home"),
      "lagrange_secrets_dir" => Path.join(root, "secrets"),
      "lagrange_restart_services" => false
    }
  end

  describe "deployment/FR-202/S13" do
    @describetag scenario: "deployment/FR-202/S13"

    @tag subject: "deployment/FR-202/S13"
    test "a guest writes and loads no profile", %{tmp_dir: root} do
      profiles = %{
        "ansible.builtin.include_role" => %{
          "name" => "confinement",
          "tasks_from" => "apparmor_profiles.yml"
        }
      }

      dir = Path.join(root, "apparmor.d")
      out = passed(root, guest(%{"lagrange_aa_dir" => dir}), tasks: [profiles])

      assert out =~ ~r/changed=0 +unreachable=0 +failed=0/
      refute File.exists?(dir)
    end

    @tag subject: "deployment/FR-202/S13"
    test "a guest's read-back drops to a second uid as its own account", %{tmp_dir: root} do
      privsep =
        role_file("confinement/tasks/rootless_sandbox.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.find(&(&1["name"] =~ "Dropping to a second uid"))

      src = Path.join(root, "privsep.j2")
      dest = Path.join(root, "privsep")
      File.write!(src, privsep["ansible.builtin.command"])

      {out, status} =
        System.cmd(
          LagrangeHost.priv() <> "/bin/render.sh",
          [
            src,
            dest,
            "@" <> role_file("confinement/defaults/main.yml"),
            JSON.encode!(Map.put(guest(), "lagrange_release_name", "shop"))
          ],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out

      assert File.read!(dest) =~
               ~r/-n shop unshare --user --map-auto --map-root-user setpriv --reuid=1000 --regid=1000 --clear-groups id -u$/
    end
  end

  describe "deployment/FR-202/S14" do
    @describetag scenario: "deployment/FR-202/S14"

    defp attachments(root, files) do
      dir = Path.join(root, "apparmor.d")
      File.mkdir_p!(dir)

      for {name, attach} <- files do
        File.write!(Path.join(dir, name), """
        abi <abi/4.0>,
        include <tunables/global>
        profile #{name} #{attach} flags=(unconfined) {
          userns,
        }
        """)
      end

      check = %{
        "ansible.builtin.include_role" => %{
          "name" => "confinement",
          "tasks_from" => "apparmor_unshare_attachments.yml"
        }
      }

      converge(root, owner(%{"lagrange_aa_dir" => dir}), tasks: [check])
    end

    @tag subject: "deployment/FR-202/S14"
    test "two files attaching unshare refuse, naming each", %{tmp_dir: root} do
      {out, status} =
        attachments(root, [
          {"demo-unshare", "/usr/bin/unshare"},
          {"shop-unshare", "/usr/bin/unshare"},
          {"bwrap", "/usr/bin/bwrap"}
        ])

      assert status != 0, out
      assert out =~ "2 profile files attach /usr/bin/unshare"
      assert out =~ Path.join([root, "apparmor.d", "demo-unshare"])
      assert out =~ Path.join([root, "apparmor.d", "shop-unshare"])
      refute out =~ Path.join([root, "apparmor.d", "bwrap"])
    end

    @tag subject: "deployment/FR-202/S14"
    test "the owner's own file alone passes", %{tmp_dir: root} do
      {out, status} =
        attachments(root, [
          {"demo-unshare", "/usr/bin/unshare"},
          {"bwrap", "/usr/bin/bwrap"}
        ])

      assert status == 0, out
    end
  end

  describe "deployment/FR-202/S15: a guest's drift" do
    @describetag scenario: "deployment/FR-202/S15"

    defp runner(root, vars) do
      check = %{
        "ansible.builtin.include_role" => %{"name" => "drift", "tasks_from" => "runner.yml"}
      }

      converge(
        root,
        Map.merge(guest(%{"lagrange_drift_ansible_core" => "2.18.6"}), vars),
        tasks: [check]
      )
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest's drift units carry its name, and the owner's keep theirs", %{tmp_dir: root} do
      assert rendered(root, "drift", "{{ lagrange_drift_unit }}", guest()) == "shop-drift"
      assert rendered(root, "drift", "{{ lagrange_drift_unit }}", owner()) == "lagrange-drift"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest with another ansible pin installs nothing, and says so", %{tmp_dir: root} do
      stub = Path.join(root, "ansible-playbook")
      File.write!(stub, "#!/bin/sh\necho 'ansible-playbook [core 2.17.0]'\n")
      File.chmod!(stub, 0o755)

      {out, status} = runner(root, %{"lagrange_drift_runner" => stub})

      assert status == 0, out
      assert out =~ "NOTICE: #{stub} is ansible-core 2.17.0, installed by the host owner demo"
      assert out =~ "this product pins 2.18.6 and installs nothing"
      assert out =~ ~r/changed=0 +unreachable=0 +failed=0/
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest on a host with no runner refuses and names the owner", %{tmp_dir: root} do
      {out, status} = runner(root, %{"lagrange_drift_runner" => Path.join(root, "absent")})

      assert status != 0, out
      assert out =~ "does not run; converge the host owner demo first"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a tenant's runner notice and refusal name the host it was given", %{tmp_dir: root} do
      stub = Path.join(root, "ansible-playbook")
      File.write!(stub, "#!/bin/sh\necho 'ansible-playbook [core 2.17.0]'\n")
      File.chmod!(stub, 0o755)

      check = %{
        "ansible.builtin.include_role" => %{"name" => "drift", "tasks_from" => "runner.yml"}
      }

      vars = tenant(%{"lagrange_drift_ansible_core" => "2.18.6"})

      {out, status} = converge(root, Map.put(vars, "lagrange_drift_runner", stub), tasks: [check])
      assert status == 0, out
      assert out =~ "NOTICE: #{stub} is ansible-core 2.17.0, installed by the host box"

      absent = Map.put(vars, "lagrange_drift_runner", Path.join(root, "absent"))
      {out, status} = converge(root, absent, tasks: [check])
      assert status != 0, out
      assert out =~ "does not run; converge the host box first"
    end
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

    @tag scenario: "deployment/FR-202/S8"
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

  describe "the ledger the host writes" do
    defp writer do
      path = Path.join(LagrangeHost.package_roles(), "platform/tasks/host_ledger_write.yml")
      [task] = YamlElixir.read_from_file!(path)

      Map.update!(task, "ansible.builtin.copy", &Map.drop(&1, ~w(owner group)))
      |> Map.put("vars", %{"lagrange_host_contract" => contract()})
    end

    defp with_filters(root) do
      plugins = Path.join(LagrangeHost.package_roles(), "platform/filter_plugins")
      [{"ANSIBLE_FILTER_PLUGINS", plugins} | systemd_stubs(root, false)]
    end

    @tag scenario: "deployment/FR-227/S1"
    test "it holds the host, the contract and each allocated row, and a tenant passes", %{
      tmp_dir: root
    } do
      passed(root, host(root), tasks: [writer()], env: with_filters(root))

      assert JSON.decode!(ledger(root)) == host_form()
      passed(root, tenant(), marked: ~w(demo shop))
    end

    test "the cohost scenario's rows are allocated, and its tenants read the ledger they write",
         %{
           tmp_dir: root
         } do
      vars = Path.join(LagrangeHost.priv(), "ansible/molecule/cohost/vars")
      scenario = &YamlElixir.read_from_file!(Path.join(vars, &1 <> ".yml"))
      demo_shop = [%{"name" => "demo", "index" => 0}, %{"name" => "shop", "index" => 1}]

      assert {:ok, scenario.("owner")["lagrange_host_allocation"]} ==
               LagrangeHost.Allocation.rows(demo_shop)

      assert {:ok, scenario.("owner_next")["lagrange_host_allocation"]} ==
               LagrangeHost.Allocation.rows(demo_shop ++ [%{"name" => "next", "index" => 2}])

      assert scenario.("owner_removed")["lagrange_host_allocation"] ==
               Enum.reject(
                 scenario.("owner")["lagrange_host_allocation"],
                 &(&1["name"] == "shop")
               )

      assert scenario.("owner_removed")["lagrange_products_removed"] == ["shop"]

      subuid = Path.join(root, "subuid")
      File.write!(subuid, "shop:265536:65536\n")
      owner = Map.put(scenario.("owner"), "lagrange_host_subuid", subuid)
      passed(root, owner, tasks: [writer()], env: with_filters(root))

      passed(root, owner, marked: ~w(demo shop))
      passed(root, scenario.("guest"), marked: ~w(demo shop))

      assert refused(root, scenario.("guest_next"), marked: ~w(demo shop)) =~
               "has no row for next"
    end

    @tag scenario: "deployment/FR-202/S8"
    test "a declaration with no allocation writes none", %{tmp_dir: root} do
      passed(root, %{"lagrange_product" => "demo"}, tasks: [writer()], env: with_filters(root))
      refute File.exists?(Path.join(root, "host.json"))
    end

    @tag scenario: "deployment/FR-202/S11"
    test "a failure before the last task leaves the old ledger", %{tmp_dir: root} do
      before = update_in(host_form()["tenants"], &Map.delete(&1, "shop"))
      failing = %{"name" => "A role fails", "ansible.builtin.fail" => %{"msg" => "stops here"}}
      tasks = ledger_tasks(root) ++ [failing, writer()]
      opts = [ledger: before, tasks: tasks, env: with_filters(root)]

      assert refused(root, host(root), opts) =~ "stops here"
      assert JSON.decode!(ledger(root)) == before
      assert refused(root, tenant(), ledger: before) =~ "has no row for shop"
    end

    @tag scenario: "deployment/FR-202/S4"
    test "a host-form ledger of another host refuses before any change", %{tmp_dir: root} do
      out = refused(root, host(root, %{"lagrange_host_name" => "next"}), ledger: host_form())
      assert out =~ "host.json names the host box, and this declaration is next"
    end

    @tag scenario: "deployment/FR-227/S1"
    test "it is the last post-task, and the lock's release follows it", %{tmp_dir: root} do
      [post] = site(root)["post_tasks"]

      assert get_in(List.last(post["block"]), ["ansible.builtin.include_role", "tasks_from"]) ==
               "host_ledger_write"

      assert from(post["always"], ~w(converge_lock_release)) != []
    end
  end

  defp role_file(path), do: Path.join(LagrangeHost.package_roles(), path)

  describe "a product's port mapper in its units" do
    defp render(root, src, vars) do
      dest = Path.join(root, Path.basename(src, ".j2"))
      defaults = "@" <> role_file("platform/defaults/main.yml")

      {out, status} =
        System.cmd(
          LagrangeHost.priv() <> "/bin/render.sh",
          [role_file(src), dest, defaults, JSON.encode!(vars)],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      File.read!(dest)
    end

    defp epmd_unit(root, row) do
      render(root, "platform/templates/product-epmd.service.j2", %{
        "lagrange_release_name" => "shop",
        "lagrange_mise_data" => "/opt/mise",
        "lagrange_erlang_version" => "28.0",
        "lagrange_product_item" => row
      })
    end

    defp slot_env(root, row) do
      render(root, "platform/templates/slot.env.j2", %{
        "lagrange_release_name" => "shop",
        "lagrange_slot" => "a",
        "lagrange_slot_ready_ask" => "",
        "lagrange_product_item" => row
      })
    end

    test "the default port renders the unit a single product has today", %{tmp_dir: root} do
      assert epmd_unit(root, Map.delete(@shop, "epmd_port")) =~
               "bin/epmd -address 127.0.0.1,::1\n"
    end

    test "a row's port reaches the unit", %{tmp_dir: root} do
      assert epmd_unit(root, @shop) =~ "bin/epmd -address 127.0.0.1,::1 -port 4371\n"
    end

    @tag scenario: "deployment/FR-206/S1", subject: "deployment/FR-206/S1"
    test "a slot on another port mapper carries the variable that finds it", %{tmp_dir: root} do
      assert slot_env(root, @shop) =~ "\nERL_EPMD_PORT=4371\n"
    end

    test "a slot on the default port mapper renders no variable", %{tmp_dir: root} do
      refute slot_env(root, Map.delete(@shop, "epmd_port")) =~ "ERL_EPMD_PORT"
    end

    @tag scenario: "deployment/FR-230/S1", subject: "deployment/FR-230/S1"
    test "a tenant's slots and port mapper come from its ledger row", %{tmp_dir: root} do
      vars = %{
        "lagrange_release_name" => "shop",
        "lagrange_slot_ready_ask" => "",
        "lagrange_host" => "box",
        "lagrange_host_ledger_held" => host_form()
      }

      for {slot, port, dist} <- [{"a", 4200, 4570}, {"b", 4300, 4670}] do
        vars = Map.put(vars, "lagrange_slot", slot)
        env = render(root, "platform/templates/slot.env.j2", vars)
        assert env =~ "\nPORT=#{port}\n"
        assert env =~ "\nERL_EPMD_PORT=4371\n"

        assert render(root, "platform/templates/slot.vm.args.j2", vars) =~
                 "inet_dist_listen_min #{dist} inet_dist_listen_max #{dist}\n"
      end
    end

    @tag scenario: "deployment/FR-230/S1", subject: "deployment/FR-230/S1"
    test "a tenant's PHX_HOST default is its row's first domain", %{tmp_dir: root} do
      shown = %{"ansible.builtin.debug" => %{"msg" => "PHX {{ lagrange_phx_host_default }}"}}
      out = passed(root, tenant(), ledger: host_form(), tasks: ledger_tasks(root) ++ [shown])
      assert out =~ ~s("msg": "PHX shop.example")
    end

    # Outside the per-product loop no lagrange_product_item is set, as on a guest's own run.
    defp outside_loop(root, src, product, products) do
      render(root, src, %{
        "lagrange_release_name" => product,
        "lagrange_products" => products,
        "lagrange_mise_data" => "/opt/mise",
        "lagrange_erlang_version" => "28.0",
        "lagrange_slot" => "a",
        "lagrange_slot_ready_ask" => ""
      })
    end

    test "a guest rendered outside the product loop reads its own entry's port", %{tmp_dir: root} do
      products = [%{"name" => "demo"}, Map.put(@shop, "epmd_port", 4370)]
      guest = &outside_loop(root, &1, "shop", products)

      assert guest.("platform/templates/product-epmd.service.j2") =~
               "bin/epmd -address 127.0.0.1,::1 -port 4370\n"

      assert guest.("platform/templates/slot.env.j2") =~ "\nERL_EPMD_PORT=4370\n"
      assert guest.("platform/files/product-epmd-names") =~ ~s|setting("EPMD_PORT", "4370")|
    end

    test "a product whose entry sets no port keeps the default port mapper", %{tmp_dir: root} do
      products = [%{"name" => "demo", "slots" => @owner_slots}, @shop]
      owner = &outside_loop(root, &1, "demo", products)

      assert owner.("platform/templates/product-epmd.service.j2") =~
               "bin/epmd -address 127.0.0.1,::1\n"

      refute owner.("platform/templates/slot.env.j2") =~ "ERL_EPMD_PORT"
      assert owner.("platform/files/product-epmd-names") =~ ~s|setting("EPMD_PORT", "4369")|
    end

    @remote_words ~w(
      ansible/molecule/cohost/files/standin-release
      ansible/roles/backups/templates/product-restore-drill.j2
      ansible/roles/host_backup/files/lagrange-host-backup
      ansible/roles/loop_host/files/lagrange-deps-drift
      ansible/roles/loop_host/files/lagrange-lane-gate
      ansible/roles/loop_host/files/lagrange-mix
      ansible/roles/loop_host/files/lagrange-prepush
      ansible/roles/loop_host/files/lagrange-rehearse
      ansible/roles/loop_host/files/lagrange-trainq
      ansible/roles/loop_host/files/lagrange-verdict
      ansible/roles/loop_host/tasks/prepush.yml
      ansible/roles/loop_host/tasks/repo.yml
      ansible/roles/loop_host/templates/heavy-seats.exs.j2
      ansible/roles/loop_host/templates/post-receive.j2
      ansible/roles/objects/tasks/host.yml
      ansible/roles/objects/tasks/main.yml
      ansible/roles/objects/templates/garage.toml.j2
      bin/deploy.sh
      bin/graders.sh
      bin/host-eval.sh
      bin/pg-upgrade.sh
      bin/probe-loop.sh
    )

    # Those files use the words as a Python variable, Garage's secret, git's remote config (also `git remote` in repo.yml and prepush.yml, `git ls-remote` in probe-loop.sh, lagrange-prepush and lagrange-rehearse), a seat's `remote:` in heavy-seats.exs.j2, a remote seat or ssh target in the loop and backup scripts, and a
    # shell variable, and
    # the stand-in release sets ERL_EPMD_PORT itself; host-eval.sh sources the slot's env,
    # which host_health_script_test.exs proves.
    # `eval` starts no distribution, so only a new `rpc` or `remote` needs ERL_EPMD_PORT.
    test "no role or script makes a release call that would miss the slot's variable", %{
      tmp_dir: _
    } do
      priv = LagrangeHost.priv()

      hits =
        for path <- Path.wildcard(Path.join(priv, "**")),
            File.regular?(path),
            text = File.read!(path),
            String.valid?(text),
            Regex.match?(~r/\b(rpc|remote)\b/, text),
            do: Path.relative_to(path, priv)

      assert Enum.sort(hits) == Enum.sort(@remote_words)
    end
  end

  describe "the firewall's port mapper rule" do
    defp firewall(root, vars) do
      dest = Path.join(root, "nftables.conf")
      defaults = "@" <> role_file("firewall/defaults/main.yml")

      table = %{
        "lagrange_default_slot_table" => @owner_slots,
        "lagrange_release_name" => "demo",
        "lagrange_accounts" => %{"serve" => %{"name" => "demo"}},
        "lagrange_uid" => 1001
      }

      {out, status} =
        System.cmd(
          LagrangeHost.priv() <> "/bin/render.sh",
          [
            role_file("firewall/templates/nftables.conf.j2"),
            dest,
            defaults,
            JSON.encode!(Map.merge(table, vars))
          ],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      File.read!(dest)
    end

    @tag scenario: "deployment/FR-206/S9", subject: "deployment/FR-206/S9"
    test "two products of one inventory share one rule", %{tmp_dir: root} do
      rendered =
        firewall(root, %{
          "lagrange_products" => [
            %{"name" => "demo", "slots" => @owner_slots},
            %{"name" => "next", "slots" => @slots}
          ]
        })

      assert rendered =~ ~s(oif lo tcp dport 4369 meta skuid != { "demo", "next" } drop\n)
      assert rendered =~ ~s(oif lo tcp dport { 4370, 4470 } meta skuid != "demo" drop\n)
      assert rendered =~ ~s(oif lo tcp dport { 4570, 4670 } meta skuid != "next" drop\n)
    end

    @tag subject: "deployment/FR-206/S3"
    test "a guest on its own port mapper has its own rule", %{tmp_dir: root} do
      rendered =
        firewall(root, %{
          "lagrange_products" => [%{"name" => "demo"}],
          "lagrange_host_guests" => [@shop]
        })

      assert rendered =~ ~s(oif lo tcp dport 4369 meta skuid != { "demo" } drop\n)
      assert rendered =~ ~s(oif lo tcp dport 4371 meta skuid != { "shop" } drop\n)
      assert rendered =~ ~s(oif lo tcp dport { 4370, 4470 } meta skuid != "demo" drop\n)
      assert rendered =~ ~s(oif lo tcp dport { 4570, 4670 } meta skuid != "shop" drop\n)
    end
  end

  describe "deployment/FR-206/S5" do
    @describetag scenario: "deployment/FR-206/S5"

    defp overlap(rows, reserved \\ LagrangeHost.Inventory.reserved_ports()),
      do: LagrangeHost.Inventory.port_overlap(rows, reserved)

    defp row(name, base, dist, epmd) do
      %{
        "name" => name,
        "slots" => %{"a" => %{"port_base" => base, "dist_port" => dist}},
        "epmd_port" => epmd
      }
    end

    defp held(%{"slots" => %{"a" => slot}, "epmd_port" => epmd}) do
      MapSet.new([
        slot["dist_port"],
        epmd | Enum.to_list(slot["port_base"]..(slot["port_base"] + 5))
      ])
    end

    property "a claim two rows share refuses naming both, and disjoint rows pass" do
      check all(
              base <- integer(20_000..20_020),
              dist <- integer(20_000..20_020),
              epmd <- integer(20_000..20_020),
              max_runs: 60
            ) do
        demo = row("demo", 20_000, 20_006, 20_007)
        shop = row("shop", base, dist, epmd)
        shared = MapSet.intersection(held(demo), held(shop))

        case Enum.min(shared, fn -> nil end) do
          nil ->
            assert overlap([demo, shop]) == :ok

          port ->
            assert overlap([demo, shop]) == {:error, "demo and shop both claim port #{port}"}
        end
      end
    end

    property "a claim on a machine port names what holds it" do
      check all(
              {reserved, claimant} <-
                member_of([
                  {9443, "the backup TLS front"},
                  {5432, "the platform cluster"},
                  {443, "Caddy"}
                ]),
              offset <- integer(0..5),
              max_runs: 12
            ) do
        shop = row("shop", reserved - offset, 30_000, 30_001)

        assert overlap([shop]) == {:error, "shop and #{claimant} both claim port #{reserved}"}
      end
    end

    @tag subject: "deployment/FR-206/S5"
    test "a reserved port added inside an allocated range names both claimants" do
      {:ok, rows} =
        LagrangeHost.Allocation.rows([
          %{"name" => "demo", "index" => 0},
          %{"name" => "shop", "index" => 1}
        ])

      reserved =
        LagrangeHost.Inventory.reserved_ports() ++ [%{"port" => 4302, "claimant" => "a probe"}]

      assert overlap(rows, reserved) == {:error, "shop and a probe both claim port 4302"}
    end

    test "two rows on one port mapper refuse" do
      rows = [
        row("demo", 30_000, 30_010, 4369),
        %{"name" => "shop", "slots" => @slots, "epmd_port" => 4369}
      ]

      assert overlap(rows) == {:error, "demo and shop both claim port 4369"}
    end
  end

  describe "deployment/FR-206/S6" do
    @describetag scenario: "deployment/FR-206/S6"

    @tag subject: "deployment/FR-206/S6"
    test "every allocated row beside the reserved ports passes" do
      {:ok, rows} =
        LagrangeHost.Allocation.rows(for i <- 0..15, do: %{"name" => "t#{i}", "index" => i})

      assert overlap(rows) == :ok
    end

    @tag subject: "deployment/FR-206/S6"
    test "no rows have no claims" do
      assert overlap([]) == :ok
    end
  end

  describe "deployment/FR-203/S3" do
    @describetag scenario: "deployment/FR-203/S3"

    @tag subject: "deployment/FR-203/S3"
    test "a guest's cutover account may not reload Caddy; the owner's may", %{tmp_dir: root} do
      template =
        Path.join([LagrangeHost.package_roles(), "accounts/templates/cutover.sudoers.j2"])

      expression = "{{ lookup('ansible.builtin.template', '#{template}') }}"

      guest = rendered(root, "accounts", expression, guest())
      assert guest =~ "shop-deploy ALL=(root) NOPASSWD:"
      assert guest =~ "/usr/bin/systemctl restart shop-ready.service"
      refute guest =~ "reload caddy.service"

      owner = rendered(root, "accounts", expression, owner())
      assert owner =~ "/usr/bin/systemctl reload caddy.service"
    end
  end

  describe "deployment/FR-203/S4" do
    @describetag scenario: "deployment/FR-203/S4"

    @tag subject: "deployment/FR-203/S4"
    test "Caddy's drop-in waits for no product once the host is shared", %{tmp_dir: root} do
      template =
        Path.join([LagrangeHost.package_roles(), "platform/templates/caddy-product.conf.j2"])

      expression = "{{ lookup('ansible.builtin.template', '#{template}') }}"

      shared = rendered(root, "platform", expression, owner())
      refute shared =~ "ready.service"
      refute shared =~ "ExecStartPre"
      assert shared =~ "TimeoutStartSec=150"

      single = %{
        "lagrange_product" => "demo",
        "lagrange_products" => [%{"name" => "demo", "slots" => @owner_slots}]
      }

      assert rendered(root, "platform", expression, single) == """
             # Managed by Ansible (role platform).
             [Unit]
             After=demo-ready.service
             Wants=demo-ready.service

             [Service]
             ExecStartPre=/usr/local/sbin/demo-wait-ready
             TimeoutStartSec=150
             EnvironmentFile=/etc/caddy/caddy.env
             StateDirectory=caddy
             StateDirectoryMode=0700
             RuntimeDirectory=caddy-admin
             RuntimeDirectoryMode=0750
             RuntimeDirectoryPreserve=yes
             """
    end
  end

  describe "deployment/FR-204/S4" do
    @describetag scenario: "deployment/FR-204/S4"

    @tag subject: "deployment/FR-204/S4"
    test "a guest naming a pooler port or a second cluster is refused by name", %{tmp_dir: root} do
      out =
        refused(root, guest(%{"lagrange_tenant_pool_port" => 6433}),
          ledger: @owner_form,
          args: ["--check"]
        )

      assert out =~ "shop is a guest of demo"
      assert out =~ "lagrange_tenant_pool_port"
      assert out =~ ~r/ok=\d+ +changed=0 .*failed=1/

      out =
        refused(
          root,
          guest(%{"lagrange_db_extra_clusters" => [%{"name" => "tenants", "port" => 5433}]}),
          ledger: @owner_form,
          args: ["--check"]
        )

      assert out =~ "lagrange_db_extra_clusters"
    end

    @tag subject: "deployment/FR-204/S4"
    test "the owner keeps its pooler", %{tmp_dir: root} do
      passed(root, owner(%{"lagrange_tenant_pool_port" => 6433}),
        ledger: @owner_form,
        args: ["--check"]
      )
    end
  end

  describe "deployment/FR-202/S2: the edge and the backups" do
    @describetag scenario: "deployment/FR-202/S2"

    @tag subject: "deployment/FR-202/S2"
    test "a guest's backups role runs its own form and none of the machine's" do
      [guest] = YamlElixir.read_from_file!(role_file("backups/tasks/main.yml"))
      [owner] = YamlElixir.read_from_file!(role_file("backups/tasks/host.yml"))

      assert guest["ansible.builtin.import_tasks"] == "own.yml"
      assert guest["when"] == "lagrange_backup_guest | bool"
      assert owner["ansible.builtin.import_tasks"] == "own.yml"
      refute Map.has_key?(owner, "when")

      [pgbackrest] =
        role_file("backups/tasks/own.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.filter(
          &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "pgbackrest.yml")
        )

      assert "not lagrange_backup_guest | bool" in pgbackrest["when"]
    end

    @tag subject: "deployment/FR-202/S2"
    test "the platform role imports the edge for the owner alone" do
      edges =
        for part <- ~w(host main) do
          Path.join(LagrangeHost.package_roles(), "platform/tasks/#{part}.yml")
          |> YamlElixir.read_from_file!()
          |> Enum.count(&(&1["ansible.builtin.import_tasks"] == "caddy.yml"))
        end

      assert edges == [1, 0]
    end
  end

  describe "deployment/FR-207/S1" do
    @describetag scenario: "deployment/FR-207/S1"

    @tag subject: "deployment/FR-207/S1"
    test "a guest's backups take no pgBackRest stanza, spool or TLS front" do
      [pgbackrest] =
        role_file("backups/tasks/own.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.filter(
          &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "pgbackrest.yml")
        )

      assert "not lagrange_backup_guest | bool" in pgbackrest["when"]

      refute File.read!(role_file("backups/tasks/own.yml")) =~ "tls_front.yml"
    end

    @tag subject: "deployment/FR-207/S1"
    test "a guest's units hold its dumps, files and objects, and none of the machine's",
         %{tmp_dir: root} do
      units = "{{ lagrange_backup_own_units | map(attribute='name') | join(' ') }}"

      assert rendered(root, "backups", units, guest()) ==
               "files-snapshot files-prune objects-sync objects-prune product-dumps"

      owner = rendered(root, "backups", units, owner())

      for unit <-
            ~w(platform-full platform-diff restore-drill wal-archive),
          do: assert(owner =~ unit, unit)
    end

    @tag subject: "deployment/FR-207/S1"
    test "a guest installs its signal and dump scripts, and no script of the clusters",
         %{tmp_dir: root} do
      scripts = "{{ lagrange_backup_own_scripts | join(' ') }}"

      assert rendered(root, "backups", scripts, guest()) ==
               "shop-backup-signal shop-product-dumps"

      assert rendered(root, "backups", scripts, owner()) ==
               "demo-backup-signal demo-wal-archive-check demo-restore demo-restore-drill " <>
                 "demo-rehearsal-export demo-product-dumps"
    end

    @tag subject: "deployment/FR-207/S1"
    test "a guest's dumps and restic repository are its own", %{tmp_dir: root} do
      paths =
        "{{ lagrange_backup_dump_dir }} {{ lagrange_backup_restic_env }} " <>
          "{{ lagrange_backup_s3_bucket }} {{ lagrange_backup_key_name }} " <>
          "{{ lagrange_backup_object_buckets | join(',') }}"

      assert rendered(root, "backups", paths, guest()) ==
               "/var/lib/shop-backup/dumps /etc/shop/backup-restic.env shop-backups shop-backup shop-assets"
    end
  end

  describe "deployment/FR-208/S3" do
    @describetag scenario: "deployment/FR-208/S3"

    @tag subject: "deployment/FR-208/S3"
    test "a guest generates no pgBackRest passphrase, and the owner does", %{tmp_dir: root} do
      secrets = "{{ lagrange_backup_own_secrets | map(attribute='name') | join(' ') }}"

      assert rendered(root, "backups", secrets, guest()) ==
               "BACKUP_ACCESS_KEY_ID BACKUP_SECRET_ACCESS_KEY RESTIC_PASSWORD " <>
                 "RCLONE_CRYPT_PASSWORD RCLONE_CRYPT_SALT"

      assert rendered(root, "backups", secrets, owner()) =~ "PGBACKREST_CIPHER_PASS"

      passphrases = "{{ lagrange_backup_passphrases | map(attribute='name') | join(' ') }}"
      refute rendered(root, "backups", passphrases, guest()) =~ "PGBACKREST_CIPHER_PASS"
    end
  end

  describe "deployment/FR-209/S8: a guest's build slice" do
    @describetag scenario: "deployment/FR-209/S8"

    @tag subject: "deployment/FR-209/S8"
    test "a guest's build slice holds the hosting extension's caps, byte for byte" do
      hosting =
        Path.join(
          LagrangeHost.package_roles(),
          "../../../../lagrange_hosting/priv/ansible/roles/sandbox_confinement/templates/product-build.slice.j2"
        )

      assert File.read!(role_file("platform/templates/product-build.slice.j2")) ==
               File.read!(hosting)
    end

    @tag subject: "deployment/FR-209/S8"
    test "the platform role writes a build slice for a guest alone, and the host the build lock" do
      [slice] =
        role_file("platform/tasks/main.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.filter(&(&1["ansible.builtin.import_tasks"] == "build_slice.yml"))

      assert slice["when"] == "lagrange_host is defined or lagrange_host_owner is defined"

      [lock] =
        role_file("platform/tasks/host.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.filter(&(&1["ansible.builtin.import_tasks"] == "build_lock.yml"))

      assert lock["when"] == "lagrange_host_cohosted | bool"

      [conf | _] = YamlElixir.read_from_file!(role_file("platform/tasks/build_lock.yml"))

      assert conf["ansible.builtin.copy"]["content"] =~
               "f /run/lagrange/build.lock 0644 root root -"
    end
  end

  describe "deployment/FR-207/S13" do
    @describetag scenario: "deployment/FR-207/S13"

    defp watched(root, vars) do
      rendered(
        root,
        "alerting",
        "{{ lagrange_alert_watched_units | join(' ') }}",
        Map.put(vars, "lagrange_pg_version", 18)
      )
      |> String.split()
    end

    @machine ~w(postgresql@18-tenants.service pgbouncer.service garage.service systemd-oomd.service)

    @tag subject: "deployment/FR-207/S13"
    test "a guest watches its own units, Caddy and the platform cluster", %{tmp_dir: root} do
      for vars <- [guest(), tenant(%{"lagrange_products" => [@shop]})] do
        units = watched(root, vars)

        assert units ==
                 ~w(shop.service shop-setup.service shop-ready.service caddy.service) ++
                   ["postgresql@18-platform.service"]

        assert Enum.all?(@machine, &(&1 not in units))
      end
    end

    @tag subject: "deployment/FR-207/S13"
    test "the owner watches the machine's units", %{tmp_dir: root} do
      units = watched(root, Map.delete(owner(), "lagrange_host_guests"))
      assert "demo.service" in units
      assert "caddy.service" in units
      assert "postgresql@18-platform.service" in units
      assert Enum.all?(@machine, &(&1 in units))
    end
  end

  describe "deployment/FR-203/S6: a route registered at runtime survives the host's reload" do
    defp after_reload(root, reloaded) do
      routes = Path.join(root, "routes")

      tasks = [
        %{
          "name" => "Caddy reloads",
          "ansible.builtin.command" => "true",
          "register" => "lagrange_caddy_reload",
          "changed_when" => reloaded
        },
        %{
          "ansible.builtin.include_role" => %{
            "name" => "platform",
            "tasks_from" => "caddy_after_reload"
          }
        }
      ]

      vars =
        owner(%{
          "lagrange_caddy_after_reload" => [
            ["sh", "-c", ~S(echo shop.example >>"$1"), "sh", routes],
            ["false"]
          ]
        })

      out = passed(root, vars, tasks: tasks)
      {out, if(File.exists?(routes), do: File.read!(routes), else: "")}
    end

    @tag subject: "deployment/FR-203/S6"
    test "the after-reload commands run once Caddy reloads, and a failing one only warns",
         %{tmp_dir: root} do
      {out, routes} = after_reload(root, true)
      assert routes == "shop.example\n"
      assert out =~ "after the Caddy reload, false exited 1"
    end

    test "a converge that does not reload Caddy runs no after-reload command", %{tmp_dir: root} do
      assert {_, ""} = after_reload(root, false)
    end

    test "the platform runs none by default", %{tmp_dir: root} do
      assert rendered(root, "platform", "{{ lagrange_caddy_after_reload | length }}", owner()) ==
               "0"
    end
  end

  describe "deployment/FR-205: a converge refuses a combined budget that does not fit" do
    defp budget(root, extra) do
      vars =
        owner(
          Map.merge(
            %{"lagrange_total_mb" => 7168, "lagrange_tenant_max_connections" => 100},
            extra
          )
        )

      converge(root, vars, tasks: from(site(root)["pre_tasks"], ~w(preflight)))
    end

    @tag subject: "deployment/FR-205/S1"
    test "the design's numbers for demo and shop fit 7168 MB", %{tmp_dir: root} do
      assert {out, 0} = budget(root, %{})
      refute out =~ "does not fit"
    end

    @tag subject: "deployment/FR-205/S2"
    test "floors that do not fit refuse, naming each product, the database and each number",
         %{tmp_dir: root} do
      assert {out, status} = budget(root, %{"lagrange_total_mb" => 2048})
      assert status != 0, out
      assert out =~ "memory budget does not fit: 2 x (demo=512 + shop=512"
      assert out =~ "database=256) = 2560MB"
      assert out =~ "exceeds MemTotal 2048MB"
    end

    @tag subject: "deployment/FR-205/S3"
    test "connections that do not fit refuse, naming each product's connections",
         %{tmp_dir: root} do
      guests = [Map.put(@shop, "db_connections", 80)]
      assert {out, status} = budget(root, %{"lagrange_host_guests" => guests})
      assert status != 0, out
      assert out =~ "platform cluster connections do not fit: demo=22 + shop=80"
      assert out =~ "reserved=10 = 112"
      assert out =~ "exceeds max_connections 100"
    end

    @tag subject: "deployment/FR-205/S4"
    test "a database's connection limit comes from the owner's row or the guest's ledger row",
         %{tmp_dir: root} do
      limit = "{{ lagrange_platform_db_connection_limit }}"

      own = [%{"name" => "demo", "slots" => @owner_slots, "db_connections" => 30}]
      assert rendered(root, "platform", limit, owner(%{"lagrange_products" => own})) == "30"
      assert rendered(root, "platform", limit, owner()) == "22"

      ledger = %{"tenants" => %{"shop" => %{"index" => 1, "db_connections" => 17}}}

      assert rendered(root, "platform", limit, guest(%{"lagrange_host_ledger_held" => ledger})) ==
               "17"

      assert rendered(root, "platform", limit, tenant(%{"lagrange_host_ledger_held" => ledger})) ==
               "17"
    end

    defp slice(root, vars) do
      template =
        Path.join(
          LagrangeHost.package_roles(),
          "confinement/templates/product.slice-20-memory.conf.j2"
        )

      rendered(
        root,
        "confinement",
        File.read!(template),
        Map.put(vars, "lagrange_total_mb", 7168)
      )
    end

    @tag subject: "deployment/FR-205/S5"
    test "a row's ceiling reaches its slice only with guests listed, MemoryMax a converge later",
         %{tmp_dir: root} do
      high = [%{"name" => "demo", "slots" => @owner_slots, "memory_high" => 3584}]
      both = [hd(high) |> Map.put("memory_max", 4480)]

      first = slice(root, owner(%{"lagrange_products" => high}))
      assert first =~ "MemoryHigh=3584M"
      refute first =~ "MemoryMax"

      assert slice(root, owner(%{"lagrange_products" => both})) =~
               ~r/MemoryHigh=3584M\nMemoryMax=4480M/

      alone = Map.delete(owner(%{"lagrange_products" => both}), "lagrange_host_guests")
      plain = slice(root, Map.delete(owner(), "lagrange_host_guests"))
      assert slice(root, alone) == plain
      refute plain =~ "MemoryHigh"
    end
  end

  describe "deployment/FR-209/S6: removing a tenant" do
    @describetag scenario: "deployment/FR-209/S6"

    @units ~w(shop.service shop@a.service shop@.service shop-epmd.service shop-ready.service
              shop-watch.service shop-watch.timer shop-heartbeat.timer shop-drift.timer
              shop-backup-dump.timer demo@a.service demo-watch.timer shopify@a.service)

    defp retire(root, imported) do
      bin = Path.join(root, "bin")
      File.mkdir_p!(bin)
      File.write!(Path.join(root, "units"), Enum.join(@units, "\n") <> "\n")

      File.write!(Path.join(bin, "systemctl"), """
      #!/bin/sh
      echo "systemctl $*" >> #{root}/calls
      case "$1" in
        list-units|list-unit-files)
          while read -r unit; do
            for p; do
              case "$p" in -*) continue ;; esac
              case "$unit" in $p) echo "$unit loaded"; break ;; esac
            done
          done < #{root}/units ;;
      esac
      exit 0
      """)

      File.chmod!(Path.join(bin, "systemctl"), 0o755)

      sites = Path.join(root, "sites")
      File.mkdir_p!(sites)

      for site <- ~w(shop.caddy shop-objects.caddy demo.caddy),
          do: File.write!(Path.join(sites, site), "")

      caddyfile = Path.join(root, "Caddyfile")
      File.write!(caddyfile, Enum.map_join(imported, &"import #{sites}/#{&1}\n"))

      vars =
        owner(%{
          "lagrange_host_guests" => [],
          "lagrange_products_removed" => ["shop"],
          "lagrange_caddy_sites" => sites,
          "lagrange_caddy_file" => caddyfile
        })

      removed = %{
        "ansible.builtin.include_role" => %{"name" => "platform", "tasks_from" => "removed"}
      }

      out =
        passed(root, vars,
          tasks: [removed],
          marked: ~w(demo shop),
          env: [{"PATH", bin <> ":" <> System.get_env("PATH")}]
        )

      {out, sites}
    end

    defp disabled(root) do
      for [unit] <-
            Regex.scan(~r/^systemctl disable --now (\S+)$/m, calls(root), capture: :all_but_first),
          do: unit
    end

    @tag subject: "deployment/FR-209/S6"
    test "every unit and timer of the retired tenant stops, timers first, and its sites go",
         %{tmp_dir: root} do
      {out, sites} = retire(root, ~w(demo.caddy))

      stopped = disabled(root)

      assert Enum.sort(stopped) ==
               Enum.sort(~w(shop.service shop@a.service shop-epmd.service shop-ready.service
                            shop-watch.service shop-watch.timer shop-heartbeat.timer
                            shop-drift.timer shop-backup-dump.timer))

      {timers, services} = Enum.split_while(stopped, &String.ends_with?(&1, ".timer"))
      assert length(timers) == 4
      refute Enum.any?(services, &String.ends_with?(&1, ".timer"))

      refute File.exists?(Path.join(sites, "shop.caddy"))
      refute File.exists?(Path.join(sites, "shop-objects.caddy"))
      assert File.exists?(Path.join(sites, "demo.caddy"))
      assert out =~ "database shop_prod, /var/lib/shop"
    end

    @tag subject: "deployment/FR-209/S6"
    test "a site file the live Caddyfile still imports stays", %{tmp_dir: root} do
      {out, sites} = retire(root, ~w(demo.caddy shop.caddy))

      assert File.exists?(Path.join(sites, "shop.caddy"))
      refute File.exists?(Path.join(sites, "shop-objects.caddy"))
      assert out =~ "kept #{sites}/shop.caddy: #{root}/Caddyfile still imports it"
    end
  end

  describe "deployment/FR-210: one host contract" do
    defp held(root, vars, pin) do
      tasks = from(site(root)["pre_tasks"], ~w(host_ledger))
      vars = Map.put(vars, "lagrange_host_contract", pin)
      converge(root, vars, tasks: tasks, ledger: Map.put(host_form(), "contract", contract()))
    end

    test "the manifest publishes the contract to the derived site", %{tmp_dir: root} do
      site(root)
      files = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])
      assert files["group_vars/all/extensions.yml"] =~ "lagrange_host_contract: #{contract()}\n"
    end

    @tag subject: "deployment/FR-210/S2"
    test "S2: a guest above the contract the ledger holds refuses, naming its owner", %{
      tmp_dir: root
    } do
      {out, status} = held(root, guest(), contract() + 1)

      assert status != 0, out

      assert out =~
               "shop's pin holds host contract #{contract() + 1}, and #{root}/host.json holds #{contract()}: " <>
                 "move demo's pin to host contract #{contract() + 1} first, then converge shop again"
    end

    @tag subject: "deployment/FR-210/S3"
    test "S3: a guest below the contract the ledger holds refuses, naming itself", %{
      tmp_dir: root
    } do
      {out, status} = held(root, guest(), contract() - 1)

      assert status != 0, out

      assert out =~
               "move shop's pin to host contract #{contract()} first, then converge shop again"
    end

    @tag subject: "deployment/FR-210/S1"
    test "a guest at the contract the ledger holds passes", %{tmp_dir: root} do
      {out, status} = held(root, guest(), contract())
      assert status == 0, out
    end

    @tag subject: "deployment/FR-210/S2"
    test "the owner prints its contract and never refuses on it", %{tmp_dir: root} do
      {out, status} = held(root, owner(), contract() + 1)

      assert status == 0, out
      assert out =~ "host contract #{contract() + 1}"
    end

    @tag subject: "deployment/FR-210/S4"
    test "S4: a guest installs no Postgres or Caddy of its pin and names each difference",
         %{tmp_dir: root} do
      bin = Path.join(root, "bin")
      File.mkdir_p!(bin)

      File.write!(Path.join(bin, "dpkg-query"), """
      #!/bin/sh
      for package; do :; done
      case "$package" in
        postgresql-18) printf '18.1-1.pgdg24.04+1' ;;
        caddy) printf '2.10.0' ;;
        *) exit 1 ;;
      esac
      """)

      File.chmod!(Path.join(bin, "dpkg-query"), 0o755)

      pins = %{
        "lagrange_pg_version" => "18",
        "lagrange_postgres_apt" => "99.0-1.bogus",
        "lagrange_caddy_apt" => "9.9.9"
      }

      task = %{
        "ansible.builtin.include_role" => %{"name" => "platform", "tasks_from" => "guest_pins"}
      }

      env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
      out = passed(root, guest(pins), tasks: [task], env: env)

      assert out =~
               "NOTICE: postgresql-18 18.1-1.pgdg24.04+1 is installed by the host owner demo; " <>
                 "this product pins LAGRANGE_POSTGRES_APT=99.0-1.bogus and installs nothing"

      assert out =~
               "NOTICE: caddy 2.10.0 is installed by the host owner demo; " <>
                 "this product pins LAGRANGE_CADDY_APT=9.9.9 and installs nothing"

      tasks = File.read!(Path.join(LagrangeHost.package_roles(), "platform/tasks/guest_pins.yml"))
      refute tasks =~ ~r/ansible\.builtin\.(apt|package|dpkg_selections)\b/

      same = %{
        pins
        | "lagrange_postgres_apt" => "18.1-1.pgdg24.04+1",
          "lagrange_caddy_apt" => "2.10.0"
      }

      refute passed(root, guest(same), tasks: [task], env: env) =~ "NOTICE"
    end
  end
end
