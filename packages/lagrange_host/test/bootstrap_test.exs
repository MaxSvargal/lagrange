defmodule LagrangeHost.BootstrapTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bootstrap Path.expand("../priv/bin/bootstrap.sh", __DIR__)
  @framework_services Path.expand("../../../services.env", __DIR__)
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp run(dir, hosts, args \\ []) do
    stubs = Path.join(dir, "stubs")
    File.mkdir_p!(stubs)
    File.mkdir_p!(Path.join(dir, "product/ops/ansible"))
    File.write!(Path.join(dir, "product/ops/host.exs"), inspect(%{release: "demo"}))
    File.write!(Path.join(dir, "product/services.env"), "LAGRANGE_SHOP=1\n")
    File.write!(Path.join(dir, "admin.pub"), "ssh-ed25519 AAAA demo\n")

    File.write!(Path.join(stubs, "ssh"), """
    #!/bin/sh
    for last; do :; done
    printf '%s\\n' "$last" >>#{dir}/ssh.calls
    case "$last" in
    *--list-hosts) printf '\\nplaybook: site.yml\\n\\n  play #1 (platform): Provision\\tTAGS: []\\n    pattern: [platform]\\n    hosts (#{hosts}):\\n' ;;
    esac
    exit 0
    """)

    File.write!(Path.join(stubs, "rsync"), "#!/bin/sh\necho \"$@\" >>#{dir}/rsync.calls\n")
    for stub <- ~w(ssh rsync), do: File.chmod!(Path.join(stubs, stub), 0o755)

    {out, status} =
      System.cmd(
        "bash",
        [@bootstrap, "--root", Path.join(dir, "product")] ++ args ++ ["203.0.113.7"],
        stderr_to_stdout: true,
        env: [
          {"PATH", stubs <> ":" <> System.get_env("PATH")},
          {"ADMIN_USER", "admin"},
          {"ADMIN_KEY", Path.join(dir, "admin.pub")},
          {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")}
        ]
      )

    {out, status, File.read!(Path.join(dir, "ssh.calls"))}
  end

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  test "the playbook runs from its directory against the inventory, limited to the host",
       %{tmp_dir: dir} do
    {out, 0, calls} = run(dir, 1, ["--limit", "demo-host"])

    plays = for line <- String.split(calls, "\n"), line =~ "ansible-playbook ", do: line
    assert length(plays) == 3, out

    for play <- plays do
      assert play =~ "cd demo-host/ops/ansible && "
      assert play =~ "ansible-playbook --limit demo-host --connection=local site.yml"
      refute play =~ "-i localhost,"
    end
  end

  test "a playbook that matches no host stops before the apply, naming --limit", %{tmp_dir: dir} do
    {out, 1, calls} = run(dir, 0)

    assert out =~ "the playbook matches 0 hosts under --limit platform, not one"
    refute calls =~ "lagrange_admin_verified"
  end

  test "the host gets the framework and product services.env, with the repo root set to match",
       %{tmp_dir: dir} do
    {out, 0, calls} = run(dir, 1)
    rsyncs = File.read!(Path.join(dir, "rsync.calls"))

    assert rsyncs =~
             "#{@framework_services} admin@203.0.113.7:demo-host/deps/lagrange/services.env",
           out

    assert [product] =
             for(
               line <- String.split(rsyncs, "\n"),
               line =~ "--relative",
               line =~ "ops/ansible",
               do: line
             )

    assert product =~ "ops/ansible services.env admin@"
    assert calls =~ "mkdir -p ~/demo-host/deps/lagrange"

    for play <- for(line <- String.split(calls, "\n"), line =~ "ansible-playbook ", do: line) do
      assert play =~ "LAGRANGE_REPO_ROOT=$HOME/demo-host ansible-playbook"
      assert play =~ "-e lagrange_repo_root=$HOME/demo-host"
    end
  end

  test "the generated group_vars read lagrange_pin from the layout bootstrap ships", %{
    tmp_dir: dir
  } do
    File.mkdir_p!(Path.join(dir, "ops"))
    File.write!(Path.join(dir, "ops/host.exs"), inspect(%{release: "demo"}))

    vars =
      LagrangeHost.Playbook.derive(
        LagrangeHost.load(dir),
        dir,
        [],
        LagrangeHost.Playbook.package_dirs(),
        [
          "POSTGRES_VERSION"
        ]
      )[
        "group_vars/all/extensions.yml"
      ]

    shipped = Path.join(dir, "demo-host")
    File.mkdir_p!(Path.join(shipped, "deps/lagrange"))
    File.cp!(@framework_services, Path.join(shipped, "deps/lagrange/services.env"))
    File.write!(Path.join(shipped, "services.env"), "LAGRANGE_SHOP=1\n")
    File.write!(Path.join(dir, "extensions.yml"), vars)

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{ansible_core()} ansible localhost -i localhost, -c local -m debug -a) ++
          [~s({"msg": "{{ lagrange_postgres_version }} {{ lagrange_pin['LAGRANGE_SHOP'] }}"})] ++
          ~w(-e @extensions.yml -e lagrange_repo_root=#{shipped}),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"LAGRANGE_SERVICES_FILE", nil},
          {"LAGRANGE_REPO_ROOT", nil}
        ]
      )

    [_, version] =
      Regex.run(~r/^LAGRANGE_POSTGRES_VERSION=(\S+)$/m, File.read!(@framework_services))

    assert status == 0, out
    assert out =~ ~s("msg": "#{version} 1")
  end

  describe "deployment/FR-437/S1" do
    @describetag scenario: "deployment/FR-437/S1"

    test "a loop host gets its inventory account and a converge from the workstation",
         %{tmp_dir: dir} do
      product = Path.join(dir, "host")
      stubs = Path.join(dir, "stubs")
      File.mkdir_p!(Path.join(product, "ops/ansible/inventory"))
      File.mkdir_p!(stubs)
      File.write!(Path.join(product, "ops/host.exs"), "%{kind: :loop_host}\n")

      File.write!(
        Path.join(product, "ops/ansible/inventory/hosts.yml"),
        "all:\n  hosts:\n    box:\n      ansible_host: 203.0.113.7\n      ansible_user: looper\n"
      )

      File.write!(Path.join(dir, "admin.pub"), "ssh-ed25519 AAAA demo\n")

      File.write!(Path.join(stubs, "ssh"), """
      #!/bin/sh
      printf '%s\\n' "$*" >>#{dir}/ssh.calls
      exit 0
      """)

      File.write!(
        Path.join(stubs, "mix"),
        "#!/bin/sh\necho \"mix $* in $PWD\" >>#{dir}/mix.calls\n"
      )

      File.write!(Path.join(stubs, "rsync"), "#!/bin/sh\necho \"$@\" >>#{dir}/rsync.calls\n")
      for stub <- ~w(ssh mix rsync), do: File.chmod!(Path.join(stubs, stub), 0o755)

      {out, status} =
        System.cmd("bash", [@bootstrap, "--root", product, "203.0.113.7"],
          stderr_to_stdout: true,
          env: [
            {"PATH", stubs <> ":" <> System.get_env("PATH")},
            {"ADMIN_USER", nil},
            {"ADMIN_KEY", Path.join(dir, "admin.pub")},
            {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")}
          ]
        )

      assert status == 0, out
      ssh = File.read!(Path.join(dir, "ssh.calls"))
      assert ssh =~ "ADMIN_USER=looper"
      assert ssh =~ "looper@203.0.113.7 sudo -n true"
      assert File.read!(Path.join(dir, "mix.calls")) =~ "mix host.converge in #{product}"
      refute File.exists?(Path.join(dir, "rsync.calls"))
    end
  end
end
