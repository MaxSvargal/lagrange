defmodule LagrangeHost.HostDeclarationTest do
  @moduledoc "`deployment/FR-227`, `deployment/FR-228/S5`: a host repo, a tenant and a product alone, and the files the playbook task writes for each."
  # Sync: cwd -- host.converge reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @allocation "ops/ansible/group_vars/all/allocation.yml"
  @tenants "ops/ansible/inventory/group_vars/all/tenants.yml"
  @host_play "Provision the host and its tenants"
  @tenant_play "Converge the product as a tenant of its host"

  defp copy(fixture, root) do
    File.cp_r!(Path.join(@fixtures, fixture), root)
    root
  end

  defp derive(root),
    do:
      LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [], [
        LagrangeHost.package_roles()
      ])

  defp generate(root) do
    config = LagrangeHost.load(root)
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derive(root))
    root
  end

  defp plays(root), do: YamlElixir.read_from_string!(derive(root)["site.yml"])

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp pre_tasks(play),
    do:
      for(
        task <- play["pre_tasks"],
        from = get_in(task, ["ansible.builtin.include_role", "tasks_from"]),
        do: from
      )

  defp memory_fact(play),
    do:
      Enum.find(
        play["pre_tasks"],
        &get_in(&1, ["ansible.builtin.set_fact", "lagrange_memtotal_mb"])
      )

  defp post_tasks(%{"post_tasks" => [post]}),
    do: Enum.map(post["block"], &get_in(&1, ["ansible.builtin.include_role", "tasks_from"]))

  defp looped(%{"tasks" => [roles]}),
    do:
      for(
        %{"loop" => _, "ansible.builtin.include_role" => %{"name" => name}} <- roles["block"],
        do: name
      )

  defp imported(%{"tasks" => [roles]}),
    do:
      for(
        %{"ansible.builtin.import_role" => %{"name" => name}} <- roles["block"],
        do: name
      )

  @hosting_part """
  %{
    edge: %{
      site: "edge/sandboxes.caddy.j2",
      handle: "edge/handle.caddy.j2",
      env: "edge/sandboxes.env.j2",
      settings: %{
        "base_domain" => :host_name,
        "tls_issuer" => {:one_of, ~w(acme internal)},
        "tls_issuer_lifetime" => :duration
      },
      required: ["base_domain"],
      exclusive: true,
      catch_all: true,
      runtime_routes: %{server: "srv0"},
      globals: ~w(on_demand_tls.ask admin),
      contract: %{"ask_port" => 4009, "slot_offsets" => %{"ask" => 1}}
    }
  }
  """

  defp package(root, name, manifest) do
    dir = Path.join([root, "packages", name, "priv/ansible/roles"])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "roles.exs"), manifest)
    dir
  end

  defp edge_derive(root, dirs),
    do:
      LagrangeHost.Playbook.derive(
        LagrangeHost.load(root),
        root,
        [],
        [LagrangeHost.package_roles() | dirs]
      )

  defp converge(root, argv, dirs \\ []) do
    test = self()

    runner = fn exe, args, _opts ->
      send(test, {:ran, exe, args})
      {"", 0}
    end

    File.cd!(root, fn ->
      Mix.Tasks.Host.Converge.run(argv,
        tools: fn _, _ -> :ok end,
        runner: runner,
        dirs: [LagrangeHost.package_roles() | dirs]
      )
    end)
  end

  describe "the declaration's kind" do
    test "a host repo loads as a host with no release, a tenant as a product", %{tmp_dir: root} do
      host = LagrangeHost.load(Path.join(@fixtures, "host"))
      assert {host.kind, host.release} == {:host, nil}

      tenant = LagrangeHost.load(Path.join(@fixtures, "shop"))
      assert {tenant.kind, tenant.release} == {:product, "shop"}

      assert LagrangeHost.load(Path.join(@fixtures, "demo")).kind == :product
      assert {:ok, [:tenant]} = LagrangeHost.Inventory.plays(tenant, Path.join(@fixtures, "shop"))
      assert {:ok, [:host, :tenant]} = LagrangeHost.Inventory.plays(tenant, root)
    end

    test "a host declaration with a release is refused", %{tmp_dir: root} do
      copy("host", root)
      put(root, "ops/host.exs", inspect(%{kind: :host, release: "box"}))

      assert_raise ArgumentError, ~r/declares a host, which has no `release`/, fn ->
        LagrangeHost.load(root)
      end
    end

    test "a host declaration that names a host or lists no tenants is refused", %{tmp_dir: root} do
      copy("shop", root)
      put(root, "ops/host.exs", inspect(%{kind: :host}))
      assert_raise ArgumentError, ~r/sets lagrange_host/, fn -> LagrangeHost.load(root) end

      File.rm!(Path.join(root, "ops/ansible/inventory/group_vars/all/product.yml"))
      assert_raise ArgumentError, ~r/lists no lagrange_tenants/, fn -> LagrangeHost.load(root) end
    end

    test "a product setting lagrange_tenants and lagrange_host together is refused naming both",
         %{tmp_dir: root} do
      copy("shop", root)
      put(root, @tenants, "lagrange_tenants:\n  - {name: shop, index: 1}\n")

      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ "sets both lagrange_tenants and lagrange_host"
      assert error.message =~ "a product alone on a machine sets neither"
    end
  end

  describe "deployment/FR-227/S2" do
    @describetag scenario: "deployment/FR-227/S2"

    @tag subject: "deployment/FR-227/S2"
    test "a host repo plans the host play alone: roles once, the ledger last", %{tmp_dir: root} do
      [play] = plays(copy("host", root))

      assert play["name"] == @host_play
      assert play["vars"] == %{"lagrange_host_tenant" => false}
      assert looped(play) == []
      assert "base" in imported(play) and "firewall" in imported(play)
      for role <- ~w(storage escrow), do: refute(role in imported(play), role)
      assert "foreign_products" in pre_tasks(play) and "preflight" in pre_tasks(play)
      assert List.last(post_tasks(play)) == "host_ledger_write"
    end

    @tag subject: "deployment/FR-227/S2"
    test "a tenant plans the tenant play alone, with no machine pre-task and no ledger write",
         %{tmp_dir: root} do
      [play] = plays(copy("shop", root))

      assert play["name"] == @tenant_play
      assert play["vars"] == %{"lagrange_host_tenant" => true}
      assert pre_tasks(play) == ~w(old_names host_ledger detect_version converge_lock)
      assert get_in(memory_fact(play), ["ansible.builtin.set_fact", "lagrange_memtotal_mb"])
      assert post_tasks(play) == ["marker"]
      assert looped(play) == ~w(accounts storage platform escrow)

      for role <- ~w(base access firewall databases),
          do: refute(role in imported(play), role)

      %{"tasks" => [roles]} = play

      assert [backups] =
               for(
                 %{"ansible.builtin.import_role" => %{"name" => "backups"} = role} <-
                   roles["block"],
                 do: role
               )

      refute Map.has_key?(backups, "tasks_from")

      refute Map.has_key?(derive(root), "group_vars/all/allocation.yml")
    end

    @tag subject: "deployment/FR-227/S2"
    test "a product alone plans both plays, the host's first", %{tmp_dir: root} do
      assert [host, tenant] = plays(copy("demo", root))
      assert {host["name"], tenant["name"]} == {@host_play, @tenant_play}
      assert looped(host) == [] and looped(tenant) != []
      assert "databases" in imported(host) and "databases" not in imported(tenant)
    end

    @tag subject: "deployment/FR-227/S2"
    test "a guest of the owner form plans the tenant play alone", %{tmp_dir: root} do
      vars = Path.join(copy("demo", root), "ops/ansible/inventory/group_vars/all")
      File.mkdir_p!(vars)
      File.write!(Path.join(vars, "owner.yml"), "lagrange_host_owner: shop\n")

      assert [%{"vars" => %{"lagrange_host_tenant" => true}}] = plays(root)
    end

    @tag subject: "deployment/FR-227/S2"
    test "each generated playbook passes ansible-playbook's syntax check", %{tmp_dir: root} do
      for fixture <- ~w(host shop demo loop_host) do
        dir = generate(copy(fixture, Path.join(root, fixture)))
        config = LagrangeHost.load(dir)
        LagrangeHost.Tools.ensure_dir(config, dir, LagrangeHost.ansible_dir())
        {exe, args, opts} = LagrangeHost.converge(config, dir, args: ["--syntax-check"])
        {out, status} = System.cmd(exe, args, opts)
        assert status == 0, "#{fixture}: #{out}"
      end
    end

    @tag subject: "deployment/FR-227/S2"
    test "host.converge --dry-run names the plays each declaration runs", %{tmp_dir: root} do
      for {fixture, want, not_want} <- [
            {"host", [@host_play], [@tenant_play]},
            {"shop", [@tenant_play], [@host_play]},
            {"demo", [@host_play, @tenant_play], []}
          ] do
        dir = generate(copy(fixture, Path.join(root, fixture)))
        out = capture_io(fn -> converge(dir, ["--dry-run"]) end)

        assert out =~ "dry run, nothing runs"
        for play <- want, do: assert(out =~ "plan note play: #{play}\n", fixture)
        for play <- not_want, do: refute(out =~ play, fixture)
        assert_received {:ran, "uvx", _args}
      end
    end
  end

  describe "deployment/FR-247/S2 and S3" do
    @describetag scenario: "deployment/FR-247/S2"

    @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

    @tag subject: "deployment/FR-247/S3"
    test "a loop host declares no release", %{tmp_dir: root} do
      copy("loop_host", root)
      assert %{kind: :loop_host, release: nil} = LagrangeHost.load(root)
      assert {:ok, [:loop]} = LagrangeHost.Inventory.plays(LagrangeHost.load(root), root)

      put(root, "ops/host.exs", inspect(%{kind: :loop_host, release: "demo"}))

      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ Path.join(root, "ops/host.exs")
      assert error.message =~ "a loop host has no `release`"
    end

    @tag subject: "deployment/FR-247/S2"
    test "a credential in a row is refused before anything runs, and its value is never shown",
         %{tmp_dir: root} do
      copy("loop_host", root)

      put(root, @loop_rows, """
      lagrange_loop_group: loopers
      lagrange_loop_owner: {name: dev1, token: abc}
      lagrange_loop_repos:
        - {name: lagrange, branch: develop}
      """)

      out =
        capture_io(:stderr, fn ->
          error = assert_raise ArgumentError, fn -> converge(root, ["--dry-run"]) end
          assert error.message =~ "dev1" and error.message =~ "token"
          refute error.message =~ "abc"
        end)

      refute out =~ "abc"
      refute_received {:ran, _exe, _args}
    end

    @tag subject: "deployment/FR-247/S2"
    test "the budget key weekly_tokens is not a credential, a name that holds one is", %{
      tmp_dir: root
    } do
      copy("loop_host", root)
      assert %{kind: :loop_host} = LagrangeHost.load(root)

      for key <- ~w(password api_key SECRET_name passphrase github_token) do
        put(root, @loop_rows, """
        lagrange_loop_owner: {name: dev2, #{key}: x}
        """)

        error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
        assert error.message =~ "dev2" and error.message =~ key
      end
    end

    @tag subject: "deployment/FR-247/S2"
    test "a repository row is checked too, and a loop host that names a host is refused",
         %{tmp_dir: root} do
      copy("loop_host", root)

      put(root, @loop_rows, """
      lagrange_loop_owner: {name: dev1}
      lagrange_loop_repos:
        - {name: lagrange, branch: develop, secret: x}
      """)

      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ "lagrange" and error.message =~ "secret"

      put(root, @loop_rows, "lagrange_host: box\n")
      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ "lagrange_host"
    end
  end

  describe "deployment/FR-297" do
    @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

    defp loop_host_with_tenant(root, group) do
      copy("loop_host_tenant", root)
      loop_rows = Path.join(root, @loop_rows)
      File.write!(loop_rows, String.replace(File.read!(loop_rows), "loopers", group))
      root
    end

    @tag scenario: "deployment/FR-297/S1"
    @tag subject: "deployment/FR-297/S1"
    test "a loop group named after a tenant's account is refused naming both, and nothing runs",
         %{tmp_dir: root} do
      for group <- ~w(demo demo-ci demo-deploy) do
        loop_host_with_tenant(Path.join(root, group), group)

        error =
          assert_raise ArgumentError, fn -> converge(Path.join(root, group), ["--dry-run"]) end

        assert error.message =~ "lagrange_loop_group #{group}", group
        assert error.message =~ "tenant demo", group
        refute_received {:ran, _exe, _args}
      end
    end

    @tag scenario: "deployment/FR-297/S2"
    @tag subject: "deployment/FR-297/S2"
    test "a loop group apart from every tenant converges", %{tmp_dir: root} do
      dir = generate(loop_host_with_tenant(root, "loopers"))
      out = capture_io(fn -> converge(dir, ["--dry-run"]) end)

      assert out =~ "dry run, nothing runs"
      assert out =~ "ansible-playbook"
    end
  end

  describe "deployment/FR-264/S2" do
    @describetag scenario: "deployment/FR-264/S2"

    @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

    test "the old list of loop accounts is refused naming the owner and the Claude account rows, and nothing runs",
         %{tmp_dir: root} do
      copy("loop_host", root)

      put(root, @loop_rows, """
      lagrange_loop_group: loopers
      lagrange_loop_accounts:
        - {name: dev1}
        - {name: dev2}
      lagrange_loop_repos:
        - {name: lagrange, branch: develop}
      """)

      error = assert_raise ArgumentError, fn -> converge(root, ["--dry-run"]) end
      assert error.message =~ "lagrange_loop_owner"
      assert error.message =~ "lagrange_loop_claude_accounts"
      refute_received {:ran, _exe, _args}
    end

    test "the owner row's repos and watch are refused naming where each belongs", %{tmp_dir: root} do
      copy("loop_host", root)

      for {key, where} <- [
            {"repos: [lagrange]", "every repository"},
            {"watch: true", "repository row"}
          ] do
        put(root, @loop_rows, """
        lagrange_loop_owner: {name: dev1, #{key}}
        lagrange_loop_repos:
          - {name: lagrange, branch: develop}
        """)

        error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
        assert error.message =~ "dev1" and error.message =~ where
      end
    end

    test "a Claude account row is checked for credentials too", %{tmp_dir: root} do
      copy("loop_host", root)

      put(root, @loop_rows, """
      lagrange_loop_owner: {name: dev1}
      lagrange_loop_claude_accounts:
        - {name: dev2, oauth_token: x}
      """)

      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ "dev2" and error.message =~ "oauth_token"
      refute error.message =~ ": x"
    end
  end

  describe "deployment/FR-264/S4" do
    @describetag scenario: "deployment/FR-264/S4"

    @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

    test "a Claude account row with both user and dir is refused naming the row, and nothing runs",
         %{tmp_dir: root} do
      copy("loop_host", root)

      put(root, @loop_rows, """
      lagrange_loop_owner: {name: dev1}
      lagrange_loop_repos:
        - {name: lagrange, branch: develop}
      lagrange_loop_claude_accounts:
        - {name: dev2, user: dev2, dir: /srv/claude/dev2}
      """)

      error = assert_raise ArgumentError, fn -> converge(root, ["--dry-run"]) end
      assert error.message =~ "dev2"
      assert error.message =~ "`user`" and error.message =~ "`dir`"
      refute_received {:ran, _exe, _args}
    end
  end

  describe "deployment/FR-228/S5" do
    @describetag scenario: "deployment/FR-228/S5"

    @tag subject: "deployment/FR-228/S5"
    test "the host fixture's allocation.yml is its tenants' allocated rows", %{tmp_dir: root} do
      fixture = Path.join(@fixtures, "host")
      config = LagrangeHost.load(fixture)
      allocation = derive(fixture)["group_vars/all/allocation.yml"]

      assert File.read!(Path.join(fixture, @allocation)) == allocation
      assert {:ok, rows} = LagrangeHost.Inventory.allocation(config, fixture)
      assert YamlElixir.read_from_string!(allocation)["lagrange_host_allocation"] == rows
      assert Enum.map(rows, & &1["epmd_port"]) == [4369, 4371]

      refute Map.has_key?(derive(copy("demo", root)), "group_vars/all/allocation.yml")
    end

    @tag subject: "deployment/FR-228/S5"
    test "a tenant row added without regenerating stops the converge naming the command", %{
      tmp_dir: root
    } do
      generate(copy("host", root))

      File.write!(
        Path.join(root, @tenants),
        "  - {name: shop2, index: 2, domains: [s2.example]}\n",
        [:append]
      )

      error = assert_raise Mix.Error, fn -> converge(root, []) end
      assert error.message =~ "allocation.yml differs from lagrange_tenants"
      assert error.message =~ "run `mix lagrange.host.playbook`"
      refute_received {:ran, _, _}

      File.rm!(Path.join(root, @allocation))
      error = assert_raise Mix.Error, fn -> converge(root, []) end
      assert error.message =~ "allocation.yml is missing; run `mix lagrange.host.playbook`"
      refute_received {:ran, _, _}

      generate(root)
      capture_io(fn -> converge(root, []) end)
      assert_received {:ran, "uvx", _args}
    end

    @tag subject: "deployment/FR-228/S5"
    test "a declaration the allocation refuses writes nothing", %{tmp_dir: root} do
      copy("host", root)
      File.write!(Path.join(root, @tenants), "  - {name: shop2, index: 1}\n", [:append])

      assert_raise ArgumentError, ~r/writes nothing: shop and shop2 both set index 1/, fn ->
        derive(root)
      end
    end
  end

  describe "deployment/FR-237/S4" do
    @describetag scenario: "deployment/FR-237/S4"

    test "an edge part reads with each field, by its package's name", %{tmp_dir: root} do
      dir = package(root, "lagrange_hosting", @hosting_part)

      assert {:ok, %{"lagrange_hosting" => part}} = LagrangeHost.Edge.parts([dir])

      assert Map.keys(part) |> Enum.sort() ==
               ~w(catch_all contract env exclusive globals handle required runtime_routes settings site)a

      assert part.settings["tls_issuer"] == {:one_of, ["acme", "internal"]}
      assert part.runtime_routes == %{server: "srv0"}
    end

    @tag subject: "deployment/FR-237/S4"
    test "runtime routes or a catch-all on a part that is not exclusive writes nothing", %{
      tmp_dir: root
    } do
      copy("host", root)

      for field <- ["runtime_routes: %{server: \"srv0\"}", "catch_all: true"] do
        dir = package(root, "lagrange_widgets", "%{edge: %{site: \"edge/w.j2\", #{field}}}")

        assert {:error, message} = LagrangeHost.Edge.parts([dir])
        assert message =~ "lagrange_widgets's edge part declares catch_all or runtime_routes"

        error = assert_raise ArgumentError, fn -> edge_derive(root, [dir]) end
        assert error.message =~ "lagrange.host.playbook writes nothing: lagrange_widgets"
      end
    end

    test "a field outside the part's ten, or a setting of no type, is refused naming the extension",
         %{tmp_dir: root} do
      dir = package(root, "lagrange_widgets", "%{edge: %{caddy: \"respond 200\"}}")

      assert {:error, "lagrange_widgets's edge part sets caddy;" <> _} =
               LagrangeHost.Edge.parts([dir])

      dir = package(root, "lagrange_widgets", "%{edge: %{settings: %{\"snippet\" => :text}}}")
      assert {:error, message} = LagrangeHost.Edge.parts([dir])
      assert message =~ "lagrange_widgets's edge setting snippet has the type :text"
    end

    test "the parts' runtime fields reach extensions.yml", %{tmp_dir: root} do
      copy("host", root)
      dir = package(root, "lagrange_hosting", @hosting_part)

      put(
        root,
        @tenants,
        "lagrange_host_name: box\nlagrange_tenants:\n  - {name: demo, index: 0, domains: [demo.example], " <>
          "extensions: [lagrange_hosting], edge: {lagrange_hosting: {base_domain: demo.example}}}\n"
      )

      vars =
        YamlElixir.read_from_string!(edge_derive(root, [dir])["group_vars/all/extensions.yml"])

      part = vars["lagrange_edge_parts"]["lagrange_hosting"]
      assert part["site"] == "edge/sandboxes.caddy.j2" and part["catch_all"] == true
      assert part["contract"]["ask_port"] == 4009
      refute Map.has_key?(part, "settings")
    end
  end

  describe "deployment/FR-236/S2" do
    @describetag scenario: "deployment/FR-236/S2"

    @tag subject: "deployment/FR-236/S2"
    test "two rows on an exclusive part write nothing and stop the converge, naming both", %{
      tmp_dir: root
    } do
      generate(copy("host", root))
      dir = package(root, "lagrange_hosting", @hosting_part)

      put(root, @tenants, """
      lagrange_host_name: box
      lagrange_tenants:
        - {name: demo, index: 0, extensions: [lagrange_hosting], edge: {lagrange_hosting: {base_domain: demo.example}}}
        - {name: shop, index: 1, extensions: [lagrange_hosting], edge: {lagrange_hosting: {base_domain: shop.example}}}
      """)

      error = assert_raise ArgumentError, fn -> edge_derive(root, [dir]) end
      assert error.message =~ "writes nothing: demo and shop both name lagrange_hosting"

      error = assert_raise Mix.Error, fn -> converge(root, [], [dir]) end
      assert error.message =~ "host.converge: demo and shop both name lagrange_hosting"
      refute_received {:ran, _, _}
    end
  end

  describe "deployment/FR-236/S3" do
    @describetag scenario: "deployment/FR-236/S3"

    @tag subject: "deployment/FR-236/S3"
    test "a setting outside its type, undeclared or left out writes nothing, naming it", %{
      tmp_dir: root
    } do
      copy("host", root)
      dir = package(root, "lagrange_hosting", @hosting_part)

      for {edge, want} <- [
            {~s({lagrange_hosting: {base_domain: "demo.example { respond 200 }"}}),
             ~s(demo's edge sets lagrange_hosting.base_domain to "demo.example { respond 200 }", which is not a host_name)},
            {"{lagrange_hosting: {base_domain: demo.example, tls_issuer: zerossl}}",
             "demo's edge sets lagrange_hosting.tls_issuer to \"zerossl\", which is not one_of acme, internal"},
            {~s({lagrange_hosting: {base_domain: demo.example, tls_issuer_lifetime: "7d { respond 200 }"}}),
             ~s(demo's edge sets lagrange_hosting.tls_issuer_lifetime to "7d { respond 200 }", which is not a duration)},
            {"{lagrange_hosting: {base_domain: demo.example, colour: red}}",
             "demo's edge sets lagrange_hosting.colour, which lagrange_hosting does not declare"},
            {"{lagrange_hosting: {tls_issuer: acme}}",
             "demo's edge leaves out lagrange_hosting.base_domain, which lagrange_hosting requires (a host_name"},
            {"{lagrange_storage: {bucket: x}}",
             "demo's edge sets lagrange_storage, which its extensions do not name"}
          ] do
        put(
          root,
          @tenants,
          "lagrange_host_name: box\nlagrange_tenants:\n  - {name: demo, index: 0, " <>
            "extensions: [lagrange_hosting], edge: #{edge}}\n"
        )

        error = assert_raise ArgumentError, fn -> edge_derive(root, [dir]) end
        assert error.message =~ "lagrange.host.playbook writes nothing: " <> want
      end
    end
  end

  describe "deployment/FR-236/S6" do
    @describetag scenario: "deployment/FR-236/S6"

    @tag subject: "deployment/FR-236/S6"
    test "a row key no requirement declares writes nothing and stops the converge", %{
      tmp_dir: root
    } do
      generate(copy("host", root))

      put(
        root,
        @tenants,
        "lagrange_host_name: box\nlagrange_tenants:\n  - {name: shop, index: 1, caddy_snippet: \"respond 200\"}\n"
      )

      error = assert_raise ArgumentError, fn -> derive(root) end

      assert error.message =~
               "writes nothing: shop sets caddy_snippet, which no requirement declares"

      error = assert_raise Mix.Error, fn -> converge(root, []) end
      assert error.message =~ "host.converge: shop sets caddy_snippet"
      refute_received {:ran, _, _}
    end
  end
end
