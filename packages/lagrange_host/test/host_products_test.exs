defmodule LagrangeHost.HostProductsTest do
  @moduledoc "`deployment/FR-094`: one host serves several products."
  # Sync: cwd -- host.converge reads the product from the working directory
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock Path.join(LagrangeHost.priv(), "bin/deploy-lock.sh")

  @flock """
  #!/bin/sh
  exec python3 -c 'import fcntl, sys
  try:
      fcntl.flock(int(sys.argv[2]), fcntl.LOCK_EX | fcntl.LOCK_NB)
  except BlockingIOError:
      sys.exit(1)' "$@"
  """

  defp product(root, products) do
    write(root, "ops/host.exs", inspect(%{release: "acme"}))

    write(
      root,
      "ops/ansible/inventory/hosts.yml",
      "all:\n  hosts:\n    box:\n      ansible_host: 10.0.0.1\n"
    )

    write(root, "ops/ansible/inventory/group_vars/all/products.yml", products)
    LagrangeHost.load(root)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  describe "deployment/FR-094/S1" do
    @describetag scenario: "deployment/FR-094/S1"

    @tag subject: "deployment/FR-094/S1"
    test "the derived tenant play runs the per-product roles once per listed product and the rest once",
         %{tmp_dir: root} do
      files = LagrangeHost.Playbook.derive(product(root, "{}\n"), root, [])
      [_host, play] = YamlElixir.read_from_string!(files["site.yml"])

      runs =
        for task <- hd(play["tasks"])["block"],
            not Map.has_key?(task, "ansible.builtin.meta"),
            not Map.has_key?(task, "ansible.builtin.set_fact") do
          case task do
            %{"ansible.builtin.include_role" => role, "loop" => loop} -> {role["name"], loop}
            %{"ansible.builtin.import_role" => role} -> {role["name"], :once}
          end
        end

      looped = for {name, "{{ lagrange_host_products }}"} <- runs, do: name
      assert looped == ~w(accounts storage platform escrow)
      assert {"confinement", :once} in runs
      assert {"backups", :once} in runs
      refute Enum.any?(runs, fn {name, _run} -> name == "firewall" end)

      assert Enum.all?(runs, fn {_name, run} -> run in [:once, "{{ lagrange_host_products }}"] end)

      assert files["group_vars/all/extensions.yml"] =~
               "lagrange_host_products: \"{{ lagrange_products | default([{'name': "
    end
  end

  describe "deployment/FR-094/S1 one product" do
    @describetag scenario: "deployment/FR-094/S1"

    @roles LagrangeHost.package_roles()
    @table ~s({"lagrange_default_slot_table": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4100, "dist_port": 4470}}})

    defp render(dir, src, roles) do
      dest = Path.join(dir, Path.basename(src, ".j2"))
      defaults = for role <- roles, do: "@" <> Path.join(@roles, "#{role}/defaults/main.yml")
      accounts = ~s({"lagrange_accounts": {"serve": {"name": "acme"}}})
      vars = defaults ++ [@table, accounts, "lagrange_release_name=acme", "lagrange_uid=1001"]

      {out, status} =
        System.cmd(LagrangeHost.priv() <> "/bin/render.sh", [Path.join(@roles, src), dest | vars],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      File.read!(dest)
    end

    @tag subject: "deployment/FR-094/S1"
    test "an inventory listing no products renders today's files", %{tmp_dir: dir} do
      assert render(dir, "platform/templates/product-ready.service.j2", ~w(platform)) == """
             # Managed by Ansible (role platform).
             [Unit]
             Description=acme platform: wait for a slot's on-demand-TLS ask endpoint
             After=acme@a.service acme@b.service

             [Service]
             Type=oneshot
             RemainAfterExit=yes
             ExecStart=/usr/local/sbin/acme-wait-ready

             [Install]
             WantedBy=multi-user.target
             """

      assert render(dir, "firewall/templates/nftables.conf.j2", ~w(firewall)) =~
               ~s(\t\toif lo tcp dport { 4369, 4370, 4470 } meta skuid != "acme" drop\n\t}\n}\n)

      assert render(dir, "backups/templates/product-files-snapshot.j2", ~w(backups)) == """
             #!/bin/sh
             # Managed by Ansible (role backups).
             set -eu
             /usr/local/sbin/acme-restic-unlock files-snapshot
             if [ ! -d /var/lib/acme/tenants ]; then
               echo "files-snapshot: no tenant root at /var/lib/acme/tenants, nothing to snapshot"
               exit 0
             fi
             exec restic --retry-lock 6h backup --one-file-system /var/lib/acme/tenants
             """
    end
  end

  describe "deployment/FR-094/S2" do
    @describetag scenario: "deployment/FR-094/S2"

    @tag subject: "deployment/FR-094/S2"
    test "two products on one index are refused before anything runs", %{tmp_dir: root} do
      product(root, """
      lagrange_tenants:
        - {name: acme, index: 1}
        - {name: reelsberry, index: 1}
      """)

      test = self()

      runner = fn exe, args, _opts ->
        send(test, {:ran, exe, args})
        {"", 0}
      end

      Mix.Task.reenable("host.converge")

      error =
        assert_raise Mix.Error, fn ->
          File.cd!(root, fn ->
            Mix.Tasks.Host.Converge.run([], tools: fn _, _ -> :ok end, runner: runner)
          end)
        end

      assert error.message =~ "acme and reelsberry both set index 1"
      refute_received {:ran, _, _}
    end

    @tag subject: "deployment/FR-094/S2"
    test "distinct indexes allocate, and an inventory listing no tenants has no rows", %{
      tmp_dir: root
    } do
      config =
        product(root, """
        lagrange_tenants:
          - {name: acme, index: 0}
          - {name: reelsberry, index: 1}
        """)

      assert {:ok, [%{"epmd_port" => 4369}, %{"epmd_port" => 4371}]} =
               LagrangeHost.Inventory.allocation(config, root)

      File.write!(Path.join(root, "ops/ansible/inventory/group_vars/all/products.yml"), "{}\n")
      assert {:ok, []} = LagrangeHost.Inventory.allocation(config, root)
    end
  end

  describe "deployment/FR-094/S5" do
    @describetag scenario: "deployment/FR-094/S5"

    defp lock_env(dir, product) do
      [
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_PRODUCT", product},
        {"LAGRANGE_DEPLOY_LOCK", Path.join(dir, "run/#{product}/deploy.lock")},
        {"LAGRANGE_DEPLOY_LOG", Path.join(dir, "log/#{product}/deploys.log")},
        {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "run/#{product}/deploy.outcome")}
      ]
    end

    defp script(sha, body),
      do: "set -euo pipefail\n. #{@lock}\ndeploy_begin #{sha} || exit 1\n#{body}\n"

    defp hold(dir, product, sha) do
      env =
        for {k, v} <- lock_env(dir, product), do: {String.to_charlist(k), String.to_charlist(v)}

      Port.open({:spawn_executable, System.find_executable("bash")}, [
        :binary,
        :exit_status,
        env: env,
        args: ["-c", script(sha, "echo held; read -r _")]
      ])
    end

    @tag subject: "deployment/FR-094/S5"
    test "two products deploy at once, each under its own lock", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "bin"))
      File.write!(Path.join(dir, "bin/flock"), @flock)
      File.chmod!(Path.join(dir, "bin/flock"), 0o755)

      paths =
        for product <- ~w(acme reelsberry) do
          {out, 0} =
            System.cmd("bash", ["-c", ". #{@lock}; echo $DEPLOY_LOCK"],
              env: [{"LAGRANGE_PRODUCT", product}]
            )

          String.trim(out)
        end

      assert paths == [
               "/var/lib/lagrange/acme/deploy/deploy.lock",
               "/var/lib/lagrange/reelsberry/deploy/deploy.lock"
             ]

      acme = hold(dir, "acme", "aaa111")
      assert_receive {^acme, {:data, "held\n"}}, 10_000
      reelsberry = hold(dir, "reelsberry", "bbb222")
      assert_receive {^reelsberry, {:data, "held\n"}}, 10_000

      {out, 1} =
        System.cmd("bash", ["-c", script("ccc333", "echo ran")],
          env: lock_env(dir, "acme"),
          stderr_to_stdout: true
        )

      assert out =~ "another deploy is running: aaa111"

      for port <- [acme, reelsberry] do
        Port.command(port, "go\n")
        assert_receive {^port, {:exit_status, 0}}, 10_000
      end
    end
  end

  describe "deployment/FR-094/S8" do
    @describetag scenario: "deployment/FR-094/S8"

    test "the refusal runs before any role", %{tmp_dir: root} do
      files = LagrangeHost.Playbook.derive(product(root, "{}\n"), root, [])
      site = files["site.yml"]

      {refusal, _} = :binary.match(site, "tasks_from: foreign_products")
      {first_role, _} = :binary.match(site, "- name: Role ")
      assert refusal < first_role
    end

    test "no role conditional embeds a template, which ansible-core refuses on a lookup's value" do
      embedded = ~r/^\s*(?:when|that|changed_when|failed_when):\s*"?[^\n]*\{\{/m

      offenders =
        for file <- Path.wildcard(Path.join(LagrangeHost.priv(), "ansible/roles/*/tasks/*.yml")),
            Regex.match?(embedded, File.read!(file)),
            do: Path.relative_to(file, LagrangeHost.priv())

      assert offenders == []
    end
  end
end
