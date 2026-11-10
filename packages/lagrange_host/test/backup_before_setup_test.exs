defmodule LagrangeHost.BackupBeforeSetupTest do
  @moduledoc "`deployment/FR-145`: the unit, the sudoers line and the dump that a deploy's backup rests on."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @two_products ~s({"lagrange_products": [{"name": "demo"}, {"name": "shop"}]})
  @clusters ~s({"lagrange_db_clusters": [{"name": "platform", "role": "platform", "port": 5432}]})

  defp render(dir, template, name, roles, vars) do
    dest = Path.join(dir, name)
    defaults = for role <- roles, do: "@#{@roles}/#{role}/defaults/main.yml"

    {out, status} =
      System.cmd(@render, [Path.join(@roles, template), dest] ++ defaults ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  describe "deployment/FR-145/S3" do
    @describetag scenario: "deployment/FR-145/S3"

    test "the unit dumps its product alone, in the backup slice", %{tmp_dir: dir} do
      unit =
        render(
          dir,
          "backups/templates/product-backup-before-setup.service.j2",
          "unit",
          ~w(platform storage backups),
          ["lagrange_product=demo", @two_products, ~s({"item": "shop"})]
        )

      assert unit =~ "Type=oneshot\n"
      assert unit =~ "Slice=demo-backup.slice\n"
      assert unit =~ "ExecStart=/usr/local/sbin/demo-product-dumps shop\n"
      refute unit =~ "OnFailure"
    end

    test "the cutover account may start its own product's unit", %{tmp_dir: dir} do
      sudoers =
        render(dir, "accounts/templates/cutover.sudoers.j2", "sudoers", ~w(accounts), [
          "lagrange_product=shop",
          @two_products
        ])

      assert sudoers =~ "/usr/bin/systemctl start shop-backup-before-setup.service,"
      refute sudoers =~ "demo-backup-before-setup"
    end

    test "the role installs one unit per product, and removes them with backups off", %{
      tmp_dir: dir
    } do
      units = Path.join(dir, "units")
      File.mkdir_p!(units)

      Path.join(@roles, "backups/tasks/before_setup.yml")
      |> File.read!()
      |> String.replace("/etc/systemd/system", units)
      |> String.replace(~r/^\s+(owner|group): root\n/m, "")
      |> then(&File.write!(Path.join(dir, "tasks.yml"), &1))

      File.mkdir_p!(Path.join(dir, "templates"))

      File.cp!(
        Path.join(@roles, "backups/templates/product-backup-before-setup.service.j2"),
        Path.join(dir, "templates/product-backup-before-setup.service.j2")
      )

      assert {out, 0} = converge(dir, true)
      assert out =~ "reloaded"

      assert Enum.sort(File.ls!(units)) ==
               ~w(demo-backup-before-setup.service shop-backup-before-setup.service)

      assert {out, 0} = converge(dir, false)
      assert out =~ "reloaded"
      assert File.ls!(units) == []
    end

    defp converge(dir, enabled) do
      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_product: demo
          lagrange_host_products: [{name: demo}, {name: shop}]
          lagrange_backups_enabled: #{enabled}
        tasks:
          - ansible.builtin.import_tasks: tasks.yml
        handlers:
          - name: Reload systemd
            ansible.builtin.debug:
              msg: reloaded
      """)

      [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true
      )
    end
  end

  describe "deployment/FR-145/S4" do
    @describetag scenario: "deployment/FR-145/S4"

    setup %{tmp_dir: dir} do
      render(
        dir,
        "backups/templates/product-product-dumps.j2",
        "dumps",
        ~w(platform storage backups),
        [
          "lagrange_product=demo",
          @two_products,
          @clusters,
          "lagrange_db_socket=/var/run/postgresql",
          "lagrange_backup_state_dir=#{dir}/state"
        ]
      )

      File.mkdir_p!(Path.join(dir, "state"))
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      stub(bin, "install", "#!/bin/sh\nfor last; do :; done\nmkdir -p \"$last\"\n")

      stub(bin, "runuser", ~S"""
      #!/bin/sh
      while [ $# -gt 0 ]; do
        case "$1" in
        -d) db=$2; shift ;;
        -f) out=$2; shift ;;
        esac
        shift
      done
      [ "$db" = shop_prod ] && { echo "pg_dump: refused"; exit 1; }
      echo dumped >"$out"
      """)

      %{bin: bin, dumps: Path.join(dir, "state/dumps"), script: Path.join(dir, "dumps")}
    end

    defp dump(ctx, args) do
      System.cmd("bash", [ctx.script | args],
        env: [{"PATH", "#{ctx.bin}:#{System.get_env("PATH")}"}],
        stderr_to_stdout: true
      )
    end

    test "a named product leaves the broken other", ctx do
      assert {out, 0} = dump(ctx, ["demo"])
      assert out =~ "dumped demo_prod"
      assert File.ls!(ctx.dumps) == ["demo_prod.dump"]
    end

    test "no name dumps every product, and names the one that failed", ctx do
      assert {out, 1} = dump(ctx, [])
      assert out =~ "dump failed for shop"
      assert File.ls!(ctx.dumps) == ["demo_prod.dump"]
    end
  end
end
