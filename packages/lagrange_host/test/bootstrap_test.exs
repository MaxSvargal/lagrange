defmodule LagrangeHost.BootstrapTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @bootstrap Path.expand("../priv/bin/bootstrap.sh", __DIR__)

  defp run(dir, hosts, args \\ []) do
    stubs = Path.join(dir, "stubs")
    File.mkdir_p!(stubs)
    File.mkdir_p!(Path.join(dir, "product/ops/ansible"))
    File.write!(Path.join(dir, "product/ops/host.exs"), inspect(%{release: "demo"}))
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

    File.write!(Path.join(stubs, "rsync"), "#!/bin/sh\nexit 0\n")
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
end
