defmodule LagrangeHost.HostTenantProvisioningTest do
  @moduledoc """
  `deployment/FR-202/S1`, `deployment/FR-206/S3`: the host provisions every allocated tenant's
  accounts, subordinate ids, drop-ins and firewall rows from `lagrange_host_rows`: the
  generated `lagrange_host_allocation`, or the owner's rows until it is generated.

  The rulesets under `test/fixtures/nftables` are the template's renders before it read
  allocated rows: a product alone with the default slot table, and an owner with one guest
  on the live machine's numbers.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @fixtures Path.expand("fixtures/nftables", __DIR__)

  defp allocation(tenants) do
    {:ok, rows} = LagrangeHost.Allocation.rows(tenants)
    rows
  end

  defp two, do: allocation([%{"name" => "demo", "index" => 0}, %{"name" => "shop", "index" => 1}])

  defp ansible(root, args, env) do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}" | args],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", @roles},
        {"LAGRANGE_PRODUCT", nil}
        | env
      ]
    )
  end

  defp play(root, vars, tasks, opts) do
    play = %{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}
    play = Map.put(play, :vars_files, opts[:vars_files] || [])
    File.write!(Path.join(root, "play.yml"), JSON.encode!([play]))
    args = ["ansible-playbook", "-i", "localhost,", "-c", "local", "play.yml" | opts[:args] || []]
    {out, status} = ansible(root, args, opts[:env] || [])
    assert status == 0, out
    out
  end

  defp ruleset(root, rows) do
    dest = Path.join(root, "nftables.conf")
    src = Path.join(@roles, "firewall/templates/nftables.conf.j2")

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          src,
          dest,
          "lagrange_product=demo",
          JSON.encode!(%{lagrange_host_rows: rows})
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "deployment/FR-206/S3" do
    @describetag subject: "deployment/FR-206/S3"

    test "a product alone at index 0 renders the ruleset it had before", %{tmp_dir: root} do
      rows = allocation([%{"name" => "demo", "index" => 0}])
      assert ruleset(root, rows) == File.read!(Path.join(@fixtures, "one_tenant.conf"))
    end

    test "two tenants render the owner and guest's ruleset byte for byte", %{tmp_dir: root} do
      assert ruleset(root, two()) == File.read!(Path.join(@fixtures, "two_tenants.conf"))
    end

    test "each port mapper port and each tenant's dist ports have one rule", %{tmp_dir: root} do
      rows =
        allocation([
          %{"name" => "demo", "index" => 0},
          %{"name" => "shop", "index" => 1},
          %{"name" => "next", "index" => 3}
        ])

      rules = Regex.scan(~r/^\t\toif lo .*$/m, ruleset(root, rows)) |> List.flatten()

      assert rules == [
               ~s(\t\toif lo tcp dport 4369 meta skuid != { "demo" } drop),
               ~s(\t\toif lo tcp dport 4371 meta skuid != { "shop" } drop),
               ~s(\t\toif lo tcp dport 4375 meta skuid != { "next" } drop),
               ~s(\t\toif lo tcp dport { 4370, 4470 } meta skuid != "demo" drop),
               ~s(\t\toif lo tcp dport { 4570, 4670 } meta skuid != "shop" drop),
               ~s(\t\toif lo tcp dport { 4970, 5070 } meta skuid != "next" drop)
             ]
    end
  end

  describe "deployment/FR-202/S1" do
    @describetag subject: "deployment/FR-202/S1"

    defp three do
      allocation([
        %{"name" => "demo", "index" => 0},
        %{"name" => "shop", "index" => 1},
        %{"name" => "next", "index" => 2}
      ])
    end

    defp own(extra \\ %{}) do
      Map.merge(
        %{
          "lagrange_release_name" => "demo",
          "lagrange_products" => [%{"name" => "demo"}],
          "lagrange_host_allocation" => three()
        },
        extra
      )
    end

    test "only allocation.yml sets the allocation the ledger and the edge read" do
      defaults =
        for file <- Path.wildcard(Path.join(@roles, "*/defaults/main.yml")),
            do: {file, YamlElixir.read_from_file!(file) || %{}}

      for {file, vars} <- defaults,
          do: refute(Map.has_key?(vars, "lagrange_host_allocation"), file)

      assert [_] = for({_, %{"lagrange_host_rows" => rows}} <- defaults, do: rows)
    end

    test "each tenant the inventory's products do not own gets its three accounts, once", %{
      tmp_dir: root
    } do
      tasks = Path.join(root, "tasks")
      File.mkdir_p!(tasks)

      File.cp!(
        Path.join(@roles, "accounts/tasks/tenant_accounts.yml"),
        Path.join(tasks, "tenant_accounts.yml")
      )

      File.write!(Path.join(tasks, "account.yml"), """
      - ansible.builtin.debug:
          msg: "ACCOUNT {{ lagrange_account.name }} {{ lagrange_account.home }} {{ lagrange_ci_forbidden_groups | join(',') }}"
      """)

      include =
        Path.join(@roles, "accounts/tasks/host.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.find(
          &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "tenant_accounts.yml")
        )
        |> put_in(
          ["ansible.builtin.include_tasks", "file"],
          Path.join(tasks, "tenant_accounts.yml")
        )

      defaults =
        Enum.map(~w(host_context accounts), &Path.join(@roles, "#{&1}/defaults/main.yml"))

      out = play(root, %{}, [include], vars_files: defaults, args: ["-e", JSON.encode!(own())])
      accounts = Regex.scan(~r/"ACCOUNT ([^"]+)"/, out, capture: :all_but_first)

      assert List.flatten(accounts) == [
               "shop /opt/shop shop,caddy,sudo,admin,postgres",
               "shop-ci /var/lib/shop-ci shop,caddy,sudo,admin,postgres",
               "shop-deploy /var/lib/shop-deploy shop,caddy,sudo,admin,postgres",
               "next /opt/next next,caddy,sudo,admin,postgres",
               "next-ci /var/lib/next-ci next,caddy,sudo,admin,postgres",
               "next-deploy /var/lib/next-deploy next,caddy,sudo,admin,postgres"
             ]

      # Once: the host play imports the host part once, and the product part has no such task.
      refute Path.join(@roles, "accounts/tasks/main.yml") |> File.read!() =~ "tenant_accounts"
    end

    test "each tenant the inventory's products do not own gets its id lines and drop-ins", %{
      tmp_dir: root
    } do
      task = %{
        "ansible.builtin.include_role" => %{
          "name" => "confinement",
          "tasks_from" => "tenants.yml"
        }
      }

      bin = Path.join(root, "bin")
      File.mkdir_p!(bin)
      File.write!(Path.join(bin, "systemctl"), "#!/bin/sh\nexit 0\n")
      File.chmod!(Path.join(bin, "systemctl"), 0o755)
      stub = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
      out = play(root, own(), [task], args: ["--check", "--diff"], env: stub)

      for {name, start} <- [{"shop", 265_536}, {"next", 331_072}],
          file <- ~w(/etc/subuid /etc/subgid) do
        assert out =~ "(item=#{name} #{file})"
        assert out =~ "+#{name}:#{start}:65536\n"
      end

      for name <- ~w(shop next),
          dropin <-
            ~w(@.service.d -workload.slice.d @.service.d/10-oom.conf -workload.slice.d/10-oom.conf) do
        assert out =~ "(item=#{name}#{dropin})"
      end

      refute out =~ "(item=demo"
    end
  end
end
