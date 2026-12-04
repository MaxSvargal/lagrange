defmodule LagrangeHost.HostEdgeTest do
  @moduledoc "`deployment/FR-229`, `deployment/FR-236`, `deployment/FR-203/S2`: the host renders each tenant's site, the extensions' edge parts and Caddy's environment from the allocation."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @templates Path.join(LagrangeHost.package_roles(), "platform/templates")
  @hosting Path.expand("../../lagrange_hosting/priv/ansible/roles", __DIR__)
  @storage Path.expand("../../lagrange_storage/priv/ansible/roles", __DIR__)
  @roles_path [LagrangeHost.package_roles(), @hosting, @storage]
  @machine """
  {
  \tadmin unix//run/caddy-admin/admin.sock|0660
  \tpersist_config off
  \tmetrics {
  \t\tper_host
  \t}
  \ton_demand_tls {
  \t\task {$LAGRANGE_ASK_ENDPOINT}
  \t}
  \tservers localhost:4009 {
  \t\tname ask
  \t}
  }
  """

  @demo %{
    "name" => "demo",
    "index" => 0,
    "domains" => ["demo.example"],
    "extensions" => ["lagrange_hosting", "lagrange_model_access"],
    "edge" => %{"lagrange_hosting" => %{"base_domain" => "demo.example"}}
  }
  @shop %{"name" => "shop", "index" => 1, "domains" => ["shop.example", "www.shop.example"]}

  defp rows!(tenants) do
    {:ok, rows} = LagrangeHost.Allocation.rows(tenants)
    rows
  end

  defp parts do
    {:ok, parts} = LagrangeHost.Edge.parts(@roles_path)
    LagrangeHost.Edge.runtime(parts)
  end

  defp render(root, template, vars) do
    dest = Path.join(root, Path.basename(template, ".j2"))

    vars =
      Map.merge(
        %{
          "lagrange_edge_parts" => parts(),
          "lagrange_edge_roles_path" => @roles_path,
          "lagrange_edge_route" => Path.join(@templates, "route.caddy.j2")
        },
        vars
      )

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [Path.expand(template, @templates), dest, JSON.encode!(vars)],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp caddy_stub(root, exit_status) do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "caddy"), """
    #!/bin/sh
    echo "caddy $*" >> "#{root}/caddy.calls"
    cat >> "#{root}/caddy.calls"
    [ #{exit_status} = 0 ] || echo "Error: adapting config using caddyfile: refused by the stub" >&2
    exit #{exit_status}
    """)

    File.chmod!(Path.join(bin, "caddy"), 0o755)
    bin <> ":" <> System.get_env("PATH")
  end

  defp sites(root, tenants, caddy_exit, machine \\ @machine, owner \\ %{}) do
    File.write!(Path.join(root, "Caddyfile.src"), machine)

    vars =
      Map.merge(
        %{
          "lagrange_edge_parts" => parts(),
          "lagrange_caddy_sites" => Path.join(root, "sites"),
          "lagrange_caddy_file" => Path.join(root, "Caddyfile"),
          "lagrange_caddy_src" => Path.join(root, "Caddyfile.src"),
          "lagrange_phx_host_default" => "demo.example",
          "lagrange_default_slot_table" => %{"a" => %{"port_base" => 4000, "dist_port" => 4370}}
        },
        if(tenants, do: %{"lagrange_host_allocation" => rows!(tenants)}, else: owner)
      )

    tasks = [
      %{
        "ansible.builtin.import_role" => %{
          "name" => "platform",
          "tasks_from" => "caddy_sites.yml"
        }
      },
      %{"name" => "Reload Caddy", "ansible.builtin.debug" => %{"msg" => "reload reached"}}
    ]

    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([%{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml", "--check", "--diff"],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", Enum.join(@roles_path, ":")},
        {"LAGRANGE_PRODUCT", nil},
        {"PATH", caddy_stub(root, caddy_exit)}
      ]
    )
  end

  defp slots_options(serving) do
    """
    \t\t\tlb_policy first
    \t\t\tlb_try_duration 30s
    \t\t\tlb_try_interval 250ms
    \t\t\thealth_uri #{serving}
    \t\t\thealth_interval 1s
    \t\t\thealth_timeout 1s
    \t\t\tstream_close_delay 1h
    """
  end

  describe "deployment/FR-229/S1" do
    @describetag scenario: "deployment/FR-229/S1"

    @tag subject: "deployment/FR-229/S1"
    test "index 1's site names both domains, both slots and the serving path, and no store", %{
      tmp_dir: root
    } do
      [_demo, shop] = rows!([@demo, @shop])

      site = render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => shop})

      assert site == """
             # Managed by Ansible (role platform), from shop's row.
             shop.example, www.shop.example {
             \tencode zstd gzip

             \thandle {
             \t\treverse_proxy 127.0.0.1:4200 127.0.0.1:4300 {
             #{slots_options("/_lagrange/serving")}\t\t}
             \t}
             }

             admin.shop.example {
             \tencode zstd gzip

             \thandle {
             \t\treverse_proxy 127.0.0.1:4205 127.0.0.1:4305 {
             #{slots_options("/_lagrange/serving")}\t\t}
             \t}
             }
             """

      refute site =~ "/store/"
      refute site =~ "{$"
    end

    @tag subject: "deployment/FR-229/S1"
    test "a row's serving path is the health check's", %{tmp_dir: root} do
      [shop] = rows!([Map.put(@shop, "serving_path", "/_shop/serving")])

      assert render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => shop}) =~
               "\t\t\thealth_uri /_shop/serving\n"
    end

    @tag subject: "deployment/FR-229/S1"
    test "the host's Caddyfile imports each tenant's site, validated as rendered", %{
      tmp_dir: root
    } do
      {out, status} =
        sites(root, [Map.delete(@demo, "extensions") |> Map.delete("edge"), @shop], 0)

      assert status == 0, out

      assert out =~ ~r/changed: \[localhost\] => \(item=shop.caddy\)/
      assert out =~ "+import #{root}/sites/demo.caddy\n+import #{root}/sites/shop.caddy\n"
      assert out =~ "+\t\treverse_proxy 127.0.0.1:4200 127.0.0.1:4300 {\n"

      calls = File.read!(Path.join(root, "caddy.calls"))
      assert calls =~ "caddy validate --adapter caddyfile --config -\n"

      assert calls =~
               "\t\tname ask\n\t}\n}\n# Managed by Ansible (role platform), from demo's row.\ndemo.example {\n"

      assert calls =~ "shop.example, www.shop.example {\n"
    end
  end

  describe "deployment/FR-094/S1" do
    @describetag scenario: "deployment/FR-094/S1"

    @tag subject: "deployment/FR-094/S1"
    test "an owner's converge keeps importing its guest's site, and refuses a guest with none", %{
      tmp_dir: root
    } do
      File.mkdir_p!(Path.join(root, "sites"))
      File.write!(Path.join(root, "sites/shop.caddy"), "shop.example {\n\trespond 200\n}\n")
      guests = %{"lagrange_host_guests" => [%{"name" => "shop"}]}

      {out, status} = sites(root, nil, 0, @machine, guests)

      assert status == 0, out
      assert out =~ "\n+}\n+import #{root}/sites/shop.caddy\n\nchanged: "

      guests = %{"lagrange_host_guests" => [%{"name" => "shop"}, %{"name" => "next"}]}
      {out, status} = sites(root, nil, 0, @machine, guests)

      assert status != 0, out
      assert out =~ "next is a guest with no site at #{root}/sites/next.caddy"
      refute out =~ "reload reached"
      refute File.exists?(Path.join(root, "Caddyfile"))
    end
  end

  describe "deployment/FR-229/S2" do
    @describetag scenario: "deployment/FR-229/S2"

    @tag subject: ["deployment/FR-229/S2", "deployment/FR-203/S2"]
    test "a site Caddy refuses stops the converge naming the tenant before any reload", %{
      tmp_dir: root
    } do
      {out, status} = sites(root, [Map.put(@shop, "domains", ["shop.example:notaport"])], 1)

      assert status != 0, out
      assert out =~ "refused by the stub"
      refute out =~ "reload reached"
      refute File.exists?(Path.join(root, "sites"))
    end

    @tag subject: "deployment/FR-229/S2"
    test "a site file Caddy refuses names its tenant before any file lands", %{tmp_dir: root} do
      bin = Path.join(root, "bin")
      File.mkdir_p!(bin)
      {out, status} = sites(root, [Map.put(@shop, "domains", ["shop.example:notaport"])], 0)
      assert status == 0, out

      File.write!(Path.join(bin, "caddy"), """
      #!/bin/sh
      echo "caddy $*" >> "#{root}/caddy.calls"
      [ "$1" = adapt ] && exit 0
      echo "Error: refused by the stub" >&2
      exit 1
      """)

      File.rm_rf!(Path.join(root, "sites"))
      {out, status} = rerun(root)
      assert status != 0, out
      assert out =~ ~r/failed: \[localhost\] \(item=shop.caddy\)/
      refute out =~ "reload reached"
      refute File.exists?(Path.join(root, "sites"))
    end
  end

  defp rerun(root) do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml", "--check", "--diff"],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", Enum.join(@roles_path, ":")},
        {"LAGRANGE_PRODUCT", nil},
        {"PATH", Path.join(root, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  describe "deployment/FR-229/S3" do
    @describetag scenario: "deployment/FR-229/S3"

    @tag subject: ["deployment/FR-229/S3", "deployment/FR-236/S1"]
    test "the hosting tenant's part renders the ask endpoint into caddy.env", %{tmp_dir: root} do
      vars = %{"lagrange_host_allocation" => rows!([@demo, @shop])}

      assert render(root, "caddy.env.j2", vars) == """
             # Managed by Ansible (role platform). Not in the repository.
             LAGRANGE_ASK_ENDPOINT=http://127.0.0.1:4009/internal/tls/authorize
             """
    end

    @tag subject: "deployment/FR-229/S3"
    test "no row naming the hosting extension renders no ask variables", %{tmp_dir: root} do
      vars = %{"lagrange_host_allocation" => rows!([Map.delete(@demo, "extensions"), @shop])}

      assert render(root, "caddy.env.j2", vars) ==
               "# Managed by Ansible (role platform). Not in the repository.\n"
    end
  end

  describe "deployment/FR-230/S4" do
    @describetag scenario: "deployment/FR-230/S4"

    @tag subject: "deployment/FR-230/S4"
    test "an owner's machine renders the upstreams its own Caddyfile reads", %{tmp_dir: root} do
      vars = %{
        "lagrange_default_slot_table" => %{
          "a" => %{"port_base" => 4000},
          "b" => %{"port_base" => 4100}
        },
        "lagrange_slot_ready_ask" => "/ready",
        "lagrange_env_existing" => %{},
        "lagrange_phx_host_default" => "owner.example"
      }

      assert render(root, "caddy.env.j2", vars) == """
             # Managed by Ansible (role platform). Not in the repository.
             LAGRANGE_ASK_ENDPOINT=http://127.0.0.1:4009/internal/tls/authorize
             LAGRANGE_ASK_UPSTREAM="127.0.0.1:4001 127.0.0.1:4101"
             LAGRANGE_TLS_ISSUER=acme
             LAGRANGE_BASE_DOMAIN=owner.example
             LAGRANGE_PLATFORM_UPSTREAM="127.0.0.1:4000 127.0.0.1:4100"
             LAGRANGE_FRAME_UPSTREAM="127.0.0.1:4002 127.0.0.1:4102"
             LAGRANGE_GALLERY_UPSTREAM="127.0.0.1:4004 127.0.0.1:4104"
             LAGRANGE_ADMIN_UPSTREAM="127.0.0.1:4005 127.0.0.1:4105"
             LAGRANGE_OBJECTS_UPSTREAM=127.0.0.1:9000
             """
    end
  end

  describe "deployment/FR-236/S5" do
    @describetag scenario: "deployment/FR-236/S5"

    @tag subject: "deployment/FR-236/S5"
    test "the upload route is in the site of the row naming lagrange_storage only", %{
      tmp_dir: root
    } do
      [demo, shop] =
        rows!([
          Map.drop(@demo, ["extensions", "edge"]),
          Map.put(@shop, "extensions", ["lagrange_storage"])
        ])

      assert render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => shop}) =~ """
             \tencode zstd gzip

             \t# A browser's direct upload: the URL was signed for the store's own
             \t# address, so the Host goes up as the upstream's, and only a PUT passes.
             \thandle_path /store/* {
             \t\t@not_put not method PUT
             \t\trespond @not_put 405
             \t\treverse_proxy 127.0.0.1:9000 {
             \t\t\theader_up Host {upstream_hostport}
             \t\t}
             \t}

             \thandle {
             """

      refute render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => demo}) =~ "/store/"
    end
  end

  describe "deployment/FR-236/S1" do
    @describetag scenario: "deployment/FR-236/S1"

    @tag subject: "deployment/FR-236/S1"
    test "the hosting part renders demo's ask site and catch-all from its slots and base domain",
         %{tmp_dir: root} do
      [demo, _shop] =
        rows!([Map.update!(@demo, "extensions", &(&1 ++ ["lagrange_storage"])), @shop])

      site =
        render(root, Path.join(@hosting, "../edge/sandboxes.caddy.j2"), %{
          "lagrange_edge_row" => demo
        })

      serving = slots_options("/_lagrange/serving")

      assert site =~
               "http://127.0.0.1:4009 {\n\tbind localhost\n\treverse_proxy 127.0.0.1:4001 127.0.0.1:4101 {\n"

      assert site =~ "https:// {\n\ttls {\n\t\ton_demand\n\t\tissuer acme\n\t}\n"

      assert site =~
               ~s|\t@frame expression {host}.matches("^frames-[0-9a-f]{32}[.]") && {host}.endsWith(".demo.example")\n| <>
                 "\thandle @frame {\n\t\treverse_proxy 127.0.0.1:4002 127.0.0.1:4102 {\n" <>
                 serving

      assert site =~
               "\t@gallery host gallery.demo.example\n\thandle @gallery {\n\t\treverse_proxy 127.0.0.1:4004 127.0.0.1:4104 {\n"

      assert site =~
               "\t@admin host admin.demo.example\n\thandle @admin {\n\t\treverse_proxy 127.0.0.1:4005 127.0.0.1:4105 {\n"

      assert site =~ "\thandle_path /_demo/assets/* {\n\t\treverse_proxy 127.0.0.1:9000\n\t}\n"

      assert site =~
               ~r"handle_path /store/\* \{.*\n\thandle \{\n\t\treverse_proxy 127.0.0.1:4000 127.0.0.1:4100 \{\n"s

      refute site =~ "{$"
    end

    @tag subject: "deployment/FR-236/S1"
    test "the hosting part carries the issuer's lifetime a row sets into the catch-all", %{
      tmp_dir: root
    } do
      edge = %{"base_domain" => "demo.example", "tls_issuer" => "internal"}

      lifetime =
        put_in(@demo, ["edge", "lagrange_hosting"], Map.put(edge, "tls_issuer_lifetime", "7d"))

      {:ok, parts} = LagrangeHost.Edge.parts(@roles_path)

      assert LagrangeHost.Edge.check([lifetime], parts) == :ok

      [demo, _shop] = rows!([lifetime, @shop])

      site =
        render(root, Path.join(@hosting, "../edge/sandboxes.caddy.j2"), %{
          "lagrange_edge_row" => demo
        })

      assert site =~
               "\ttls {\n\t\ton_demand\n\t\tissuer internal {\n\t\t\tlifetime 7d\n\t\t}\n\t}\n"

      [plain, _shop] = rows!([put_in(@demo, ["edge", "lagrange_hosting"], edge), @shop])

      site =
        render(root, Path.join(@hosting, "../edge/sandboxes.caddy.j2"), %{
          "lagrange_edge_row" => plain
        })

      assert site =~ "\ttls {\n\t\ton_demand\n\t\tissuer internal\n\t}\n"
    end

    @tag subject: ["deployment/FR-236/S1", "deployment/FR-236/S4"]
    test "demo renders the catch-all and no site of its own, imported after shop's", %{
      tmp_dir: root
    } do
      {out, status} = sites(root, [@demo, @shop], 0)
      assert status == 0, out

      assert out =~
               "+import #{root}/sites/shop.caddy\n+import #{root}/sites/demo-lagrange_hosting.caddy\n"

      refute out =~ "sites/demo.caddy"
      assert out =~ ~r/changed: \[localhost\] => \(item=demo-lagrange_hosting.caddy\)/

      [_, shop_site] =
        Regex.run(~r/item=shop.caddy\).*?\n(.*?)(?:changed|ok): /s, out)

      refute shop_site =~ "frames-"
      refute shop_site =~ "4009"
    end
  end

  describe "deployment/FR-236/S6" do
    @describetag scenario: "deployment/FR-236/S6"

    @tag subject: "deployment/FR-236/S6"
    test "a machine Caddyfile defining a site stops the converge naming the file", %{
      tmp_dir: root
    } do
      {out, status} = sites(root, [@shop], 0, @machine <> "\nshop.example {\n\trespond 200\n}\n")

      assert status != 0, out
      assert out =~ "#{root}/Caddyfile.src defines shop.example after its global options"
      refute File.exists?(Path.join(root, "sites"))
      refute out =~ "reload reached"
    end

    @tag subject: "deployment/FR-236/S6"
    test "the ask port is the hosting row's claim, and a second claim on it names both" do
      {:ok, parts} = LagrangeHost.Edge.parts(@roles_path)
      rows = rows!([@demo, Map.put(@shop, "extensions", ["edge_probe"])])
      reserved = LagrangeHost.Inventory.reserved_ports()

      assert LagrangeHost.Inventory.port_overlap(
               rows,
               reserved ++ LagrangeHost.Edge.contract_ports(rows, parts)
             ) == :ok

      probe = Map.put(parts, "edge_probe", %{exclusive: true, contract: %{"ask_port" => 4009}})

      assert LagrangeHost.Inventory.port_overlap(
               rows,
               reserved ++ LagrangeHost.Edge.contract_ports(rows, probe)
             ) ==
               {:error,
                "demo's lagrange_hosting ask_port and shop's edge_probe ask_port both claim port 4009"}
    end

    @tag subject: "deployment/FR-236/S6"
    test "a machine Caddyfile missing a part's global option names it", %{tmp_dir: root} do
      machine = "{\n\tadmin off\n\tpersist_config off\n}\n"
      {out, status} = sites(root, [@demo, @shop], 0, machine)

      assert status != 0, out
      assert out =~ "Caddyfile.src sets no on_demand_tls.ask, servers.ask, metrics.per_host"
      refute File.exists?(Path.join(root, "sites"))

      # The host adapts the machine file alone, read on the controller and
      # fed on stdin: its path on the controller is not a path on the host.
      assert File.read!(Path.join(root, "caddy.calls")) =~
               "caddy adapt --adapter caddyfile --config /dev/stdin\n" <> machine <> "\n"
    end
  end

  defp slot_env(root, vars) do
    dest = Path.join(root, "slot.env")

    vars =
      Map.merge(
        %{
          "lagrange_slot" => "a",
          "lagrange_slot_ready_ask" => "",
          "lagrange_release_name" => "shop"
        },
        vars
      )

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          Path.join(@templates, "slot.env.j2"),
          dest,
          "@" <> Path.join(@templates, "../defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp route(name, hosts, offset),
    do: %{"name" => name, "hosts" => hosts, "port_offset" => offset}

  describe "deployment/FR-1940/S1" do
    @describetag scenario: "deployment/FR-1940/S1"

    @tag subject: "deployment/FR-1940/S1"
    test "a row naming no routes serves web on its domains and admin on admin. and its first",
         %{tmp_dir: root} do
      [_demo, shop] =
        rows!([
          Map.drop(@demo, ["extensions", "edge"]),
          Map.put(@shop, "extensions", ["lagrange_storage"])
        ])

      assert shop["routes"] == [
               route("web", ["shop.example", "www.shop.example"], 0),
               route("admin", ["admin.shop.example"], 5)
             ]

      site = render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => shop})
      [web, admin] = String.split(site, "\n\nadmin.shop.example {\n")

      assert web =~ "shop.example, www.shop.example {\n"
      assert web =~ "handle_path /store/*"

      assert admin ==
               "\tencode zstd gzip\n\n\thandle {\n" <>
                 "\t\treverse_proxy 127.0.0.1:4205 127.0.0.1:4305 {\n" <>
                 slots_options("/_lagrange/serving") <> "\t\t}\n\t}\n}\n"
    end

    @tag subject: "deployment/FR-1940/S1"
    test "the converge renders and validates each row's routes", %{tmp_dir: root} do
      {out, status} = sites(root, [@demo, @shop], 0)
      assert status == 0, out

      assert out =~ "+admin.shop.example {\n"
      assert out =~ "+\t\treverse_proxy 127.0.0.1:4205 127.0.0.1:4305 {\n"
      assert out =~ "+\t@admin host admin.demo.example\n"
      assert out =~ "+\t\treverse_proxy 127.0.0.1:4005 127.0.0.1:4105 {\n"

      assert File.read!(Path.join(root, "caddy.calls")) =~
               "\t}\n}\n\nadmin.shop.example {\n\tencode zstd gzip\n\n\thandle {\n"
    end
  end

  describe "deployment/FR-1940/S2" do
    @describetag scenario: "deployment/FR-1940/S2"

    @tag subject: "deployment/FR-1940/S2"
    test "a row's routes rename a host or leave admin out", %{tmp_dir: root} do
      web = route("web", ["shop.example", "www.shop.example"], 0)

      [renamed] =
        rows!([Map.put(@shop, "routes", [web, route("admin", ["console.shop.example"], 5)])])

      site = render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => renamed})

      assert site =~
               "\n\nconsole.shop.example {\n\tencode zstd gzip\n\n\thandle {\n\t\treverse_proxy 127.0.0.1:4205 127.0.0.1:4305 {\n"

      refute site =~ "admin.shop.example"

      [web_only] = rows!([Map.put(@shop, "routes", [web])])
      assert web_only["routes"] == [web]
      site = render(root, "tenant-site.caddy.j2", %{"lagrange_edge_row" => web_only})

      refute site =~ "4205"
      assert String.ends_with?(site, "\t\t\tstream_close_delay 1h\n\t\t}\n\t}\n}\n")
      assert length(String.split(site, " {\n\tencode")) == 2
    end

    @tag subject: "deployment/FR-1940/S2"
    test "a row with no domain and no routes has no routes" do
      [shop] = rows!([Map.delete(@shop, "domains")])
      refute Map.has_key?(shop, "routes")
    end
  end

  describe "deployment/FR-1940/S3" do
    @describetag scenario: "deployment/FR-1940/S3"

    @tag subject: "deployment/FR-1940/S3"
    test "routes outside their shape are refused naming the row" do
      {:ok, parts} = LagrangeHost.Edge.parts(@roles_path)
      check = &LagrangeHost.Edge.check([Map.put(@shop, "routes", &1)], parts)
      web = route("web", ["shop.example"], 0)

      assert check.("admin.shop.example { respond 200 }") ==
               {:error,
                ~s(shop sets routes to "admin.shop.example { respond 200 }"; routes are a list of one route or more)}

      assert check.([web, route("admin", ["admin.shop.example { respond 200 }"], 5)]) ==
               {:error,
                ~s(shop sets the route %{"hosts" => ["admin.shop.example { respond 200 }"], "name" => "admin", "port_offset" => 5}; ) <>
                  "a route holds a name (a lowercase word), hosts (a host_name, a DNS name, one or more) " <>
                  "and a port_offset from 0 to 5"}

      for bad <- [
            route("admin", ["admin.shop.example"], 6),
            route("Admin", ["admin.shop.example"], 5),
            route("admin", [], 5),
            Map.put(route("admin", ["admin.shop.example"], 5), "tls", "internal")
          ] do
        assert {:error, "shop sets the route " <> _} = check.([web, bad])
      end

      assert check.([web, route("web", ["www.shop.example"], 0)]) ==
               {:error, "shop names the route web twice"}

      assert {:error, "shop sets routes to [];" <> _} = check.([])
      assert check.([web, route("admin", ["console.shop.example"], 5)]) == :ok
    end
  end

  describe "deployment/FR-1940/S4" do
    @describetag scenario: "deployment/FR-1940/S4"

    @tag subject: "deployment/FR-1940/S4"
    test "a catch-all row serves its routes but web through the platform's route alone", %{
      tmp_dir: root
    } do
      sandboxes = Path.join(@hosting, "../edge/sandboxes.caddy.j2")

      [demo, _shop] =
        rows!([Map.put(@demo, "domains", ["demo.example", "www.demo.example"]), @shop])

      site = render(root, sandboxes, %{"lagrange_edge_row" => demo})

      assert site =~
               "}\n\n\t@admin host admin.demo.example\n\thandle @admin {\n" <>
                 "\t\treverse_proxy 127.0.0.1:4005 127.0.0.1:4105 {\n" <>
                 slots_options("/_lagrange/serving") <>
                 "\t\t}\n\t}\n\n\thandle_path /_demo/assets/*"

      assert length(String.split(site, "@admin host")) == 2
      refute site =~ "@web"

      web = route("web", ["demo.example"], 0)
      admin = route("admin", ["admin.demo.example", "ops.demo.example"], 5)

      [two, _shop] = rows!([Map.put(@demo, "routes", [web, admin]), @shop])

      assert render(root, sandboxes, %{"lagrange_edge_row" => two}) =~
               "\t@admin host admin.demo.example ops.demo.example\n"

      [web_only, _shop] = rows!([Map.put(@demo, "routes", [web]), @shop])
      refute render(root, sandboxes, %{"lagrange_edge_row" => web_only}) =~ "@admin"
    end
  end

  describe "deployment/FR-1940/S5" do
    @describetag scenario: "deployment/FR-1940/S5"

    @tag subject: "deployment/FR-1940/S5"
    test "the release reads each route's host and port from the row the edge routes", %{
      tmp_dir: root
    } do
      [_demo, shop] = allocation = rows!([@demo, @shop])
      held = Map.new(allocation, &{&1["name"], Map.delete(&1, "name")})
      guest = %{"lagrange_product" => "shop", "lagrange_host" => "box"}

      own =
        slot_env(root, %{
          "lagrange_product" => "shop",
          "lagrange_host_allocation" => allocation,
          "lagrange_product_item" => shop
        })

      ledger = &slot_env(root, Map.put(guest, "lagrange_host_ledger_held", %{"tenants" => &1}))

      for env <- [own, ledger.(held)] do
        assert env =~ "\nWEB_PORT=4200\nLAGRANGE_WEB_HOST=shop.example\n"
        assert env =~ "\nADMIN_PORT=4205\nLAGRANGE_ADMIN_HOST=admin.shop.example\n"
      end

      web = route("web", ["shop.example"], 0)

      console =
        put_in(held, ["shop", "routes"], [web, route("admin", ["console.shop.example"], 5)])

      assert ledger.(console) =~ "\nADMIN_PORT=4205\nLAGRANGE_ADMIN_HOST=console.shop.example\n"

      refute ledger.(put_in(held, ["shop", "routes"], [web])) =~ "ADMIN"
    end

    @tag subject: "deployment/FR-1940/S5"
    test "a product with no row or an older ledger row takes the default from its PHX_HOST", %{
      tmp_dir: root
    } do
      solo = %{
        "lagrange_product" => "solo",
        "lagrange_env_existing" => %{"PHX_HOST" => "solo.example"},
        "lagrange_default_slot_table" => %{"a" => %{"port_base" => 4000, "dist_port" => 4370}}
      }

      assert slot_env(root, solo) =~ "\nADMIN_PORT=4005\nLAGRANGE_ADMIN_HOST=admin.solo.example\n"
      refute slot_env(root, Map.delete(solo, "lagrange_env_existing")) =~ "ADMIN"

      [_demo, shop] = rows!([@demo, @shop])
      before = %{"shop" => shop |> Map.delete("name") |> Map.delete("routes")}

      assert slot_env(root, %{
               "lagrange_product" => "shop",
               "lagrange_host" => "box",
               "lagrange_host_ledger_held" => %{"tenants" => before},
               "lagrange_phx_host_default" => "shop.example"
             }) =~ "\nADMIN_PORT=4205\nLAGRANGE_ADMIN_HOST=admin.shop.example\n"
    end
  end
end
