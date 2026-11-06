defmodule LagrangeHost.HostEdgeTest do
  @moduledoc "`deployment/FR-229`, `deployment/FR-203/S2`: the host renders each tenant's site and Caddy's environment from the allocation."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @templates Path.join(LagrangeHost.package_roles(), "platform/templates")

  @demo %{
    "name" => "demo",
    "index" => 0,
    "domains" => ["demo.example"],
    "extensions" => ["lagrange_hosting", "lagrange_model_access"]
  }
  @shop %{"name" => "shop", "index" => 1, "domains" => ["shop.example", "www.shop.example"]}

  defp rows!(tenants) do
    {:ok, rows} = LagrangeHost.Allocation.rows(tenants)
    rows
  end

  defp render(root, template, vars) do
    dest = Path.join(root, Path.basename(template, ".j2"))

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [Path.join(@templates, template), dest, JSON.encode!(vars)],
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

  defp sites(root, tenants, caddy_exit) do
    File.write!(Path.join(root, "Caddyfile.src"), "{\n}\n")

    vars = %{
      "lagrange_host_allocation" => rows!(tenants),
      "lagrange_caddy_sites" => Path.join(root, "sites"),
      "lagrange_caddy_file" => Path.join(root, "Caddyfile"),
      "lagrange_caddy_src" => Path.join(root, "Caddyfile.src")
    }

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

    System.cmd(
      "uvx",
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml", "--check", "--diff"],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"LAGRANGE_PRODUCT", nil},
        {"PATH", caddy_stub(root, caddy_exit)}
      ]
    )
  end

  describe "deployment/FR-229/S1" do
    @describetag scenario: "deployment/FR-229/S1"

    @tag subject: "deployment/FR-229/S1"
    test "index 1's site names both domains, both slots, the serving path and the store", %{
      tmp_dir: root
    } do
      [_demo, shop] = rows!([@demo, @shop])

      site = render(root, "tenant-site.caddy.j2", %{"item" => shop})

      assert site == """
             # Managed by Ansible (role platform), from shop's row.
             shop.example, www.shop.example {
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
             \t\treverse_proxy 127.0.0.1:4200 127.0.0.1:4300 {
             \t\t\tlb_policy first
             \t\t\thealth_uri /_lagrange/serving
             \t\t\thealth_interval 1s
             \t\t}
             \t}
             }
             """

      refute site =~ "{$"
    end

    @tag subject: "deployment/FR-229/S1"
    test "a row's serving path is the health check's", %{tmp_dir: root} do
      [shop] = rows!([Map.put(@shop, "serving_path", "/_shop/serving")])

      assert render(root, "tenant-site.caddy.j2", %{"item" => shop}) =~
               "\t\t\thealth_uri /_shop/serving\n"
    end

    @tag subject: "deployment/FR-229/S1"
    test "the host's Caddyfile imports each tenant's site, validated as rendered", %{
      tmp_dir: root
    } do
      {out, status} = sites(root, [@demo, @shop], 0)
      assert status == 0, out

      assert out =~ ~r/changed: \[localhost\] => \(item=shop\)/
      assert out =~ "+import #{root}/sites/demo.caddy\n+import #{root}/sites/shop.caddy\n"
      assert out =~ "+\t\treverse_proxy 127.0.0.1:4200 127.0.0.1:4300 {\n"

      calls = File.read!(Path.join(root, "caddy.calls"))
      assert calls =~ "caddy validate --adapter caddyfile --config -\n"
      assert calls =~ "demo.example {\n"
      assert calls =~ "shop.example, www.shop.example {\n"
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
      assert out =~ ~r/failed: \[localhost\] \(item=shop\)/
      assert out =~ "refused by the stub"
      refute out =~ "reload reached"
      refute File.exists?(Path.join(root, "sites"))
      assert File.read!(Path.join(root, "caddy.calls")) =~ "shop.example:notaport {\n"
    end
  end

  describe "deployment/FR-229/S3" do
    @describetag scenario: "deployment/FR-229/S3"

    @tag subject: "deployment/FR-229/S3"
    test "the hosting tenant's slots are the ask and platform upstreams", %{tmp_dir: root} do
      vars = %{"lagrange_host_allocation" => rows!([@demo, @shop])}

      assert render(root, "caddy.env.j2", vars) == """
             # Managed by Ansible (role platform). Not in the repository.
             LAGRANGE_ASK_ENDPOINT=http://127.0.0.1:4009/internal/tls/authorize
             LAGRANGE_ASK_UPSTREAM="127.0.0.1:4001 127.0.0.1:4101"
             LAGRANGE_TLS_ISSUER=acme
             LAGRANGE_BASE_DOMAIN=demo.example
             LAGRANGE_PLATFORM_UPSTREAM="127.0.0.1:4000 127.0.0.1:4100"
             LAGRANGE_FRAME_UPSTREAM="127.0.0.1:4002 127.0.0.1:4102"
             LAGRANGE_GALLERY_UPSTREAM="127.0.0.1:4004 127.0.0.1:4104"
             LAGRANGE_ADMIN_UPSTREAM="127.0.0.1:4005 127.0.0.1:4105"
             LAGRANGE_OBJECTS_UPSTREAM=127.0.0.1:9000
             """
    end

    @tag subject: "deployment/FR-229/S3"
    test "no row naming the hosting extension renders no ask variables", %{tmp_dir: root} do
      vars = %{"lagrange_host_allocation" => rows!([Map.delete(@demo, "extensions"), @shop])}

      assert render(root, "caddy.env.j2", vars) == """
             # Managed by Ansible (role platform). Not in the repository.
             LAGRANGE_TLS_ISSUER=acme
             LAGRANGE_OBJECTS_UPSTREAM=127.0.0.1:9000
             """
    end
  end
end
