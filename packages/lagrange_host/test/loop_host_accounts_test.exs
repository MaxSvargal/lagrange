# protects: a loop host's converge stops before any task changes the host when a row names an account the host lacks, and creates no account (deployment/FR-247)
defmodule LagrangeHost.LoopHostAccountsTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir
  @moduletag scenario: "deployment/FR-247/S1"

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks/accounts_exist.yml")

  # `getent passwd NAME` answers for the accounts in `present`; `useradd` and `adduser` log a call.
  defp stubs(dir, present) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, "created.log"), "")

    File.write!(Path.join(bin, "getent"), """
    #!/bin/sh
    [ "$1" = passwd ] || exit 1
    for name in #{Enum.join(present, " ")}; do
      [ "$name" = "$2" ] && { echo "$2:x:1000:1000::/home/$2:/bin/bash"; exit 0; }
    done
    exit 2
    """)

    for tool <- ~w(useradd adduser) do
      File.write!(Path.join(bin, tool), "#!/bin/sh\necho \"$0 $*\" >> \"#{dir}/created.log\"\n")
      File.chmod!(Path.join(bin, tool), 0o755)
    end

    File.chmod!(Path.join(bin, "getent"), 0o755)
  end

  defp converge(dir, accounts, flags \\ []) do
    File.write!(Path.join(dir, "tasks.yml"), File.read!(@tasks))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_loop_accounts: #{JSON.encode!(Enum.map(accounts, &%{"name" => &1}))}
        lagrange_loop_repos: []
      tasks:
        - ansible.builtin.import_tasks: tasks.yml
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml) ++ flags,
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  test "accounts that exist pass, and nothing changes", %{tmp_dir: dir} do
    stubs(dir, ~w(dev1 dev2))
    assert {out, 0} = converge(dir, ~w(dev1 dev2))
    assert out =~ ~r/failed=0/
    assert out =~ ~r/changed=0/
  end

  test "a missing account is named with the command that adds it, and none is created",
       %{tmp_dir: dir} do
    stubs(dir, ~w(dev1 dev2))
    assert {out, status} = converge(dir, ~w(dev1 dev3))

    assert status != 0
    assert out =~ "The account dev3 does not exist on this host"
    assert out =~ "mix host.person add dev3"
    refute out =~ "dev1 does not"
    assert File.read!(Path.join(dir, "created.log")) == ""
  end

  test "several missing accounts are all named, in check mode too", %{tmp_dir: dir} do
    stubs(dir, ~w(dev1))
    assert {out, status} = converge(dir, ~w(dev1 dev2 dev3), ["--check"])

    assert status != 0
    assert out =~ "The accounts dev2, dev3 do not exist"
    assert out =~ "mix host.person add dev2"
    assert out =~ "mix host.person add dev3"
  end
end
