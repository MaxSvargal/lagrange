# protects: deployment/FR-013/S2, the accounts role strips only service accounts of their keys: it refuses,
# naming the account, a login account with a home under /home or a person of lagrange_persons
defmodule LagrangeHost.AccountsPersonGuardTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-013/S2"

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp converge(dir, account, passwd, persons \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "getent"), "#!/bin/sh\necho '#{passwd}'\n")
    File.chmod!(Path.join(bin, "getent"), 0o755)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{lagrange_persons: persons},
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "accounts",
                "tasks_from" => "account.yml"
              },
              "vars" => %{"lagrange_account" => account}
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp account(name, home),
    do: %{"name" => name, "home" => home, "create_home" => false, "nologin_only" => false}

  test "a login account with a home under /home is refused before anything changes", %{
    tmp_dir: dir
  } do
    {out, code} =
      converge(dir, account("ana", "/home/ana"), "ana:x:1001:1001::/home/ana:/bin/bash")

    assert code != 0, out
    assert out =~ "refused: ana is a person's account", out
    refute out =~ "TASK [accounts : The group]", out
  end

  test "an account lagrange_persons names is refused whatever its passwd row", %{tmp_dir: dir} do
    {out, code} =
      converge(
        dir,
        account("ivan", "/var/lib/ivan"),
        "ivan:x:998:998::/var/lib/ivan:/usr/sbin/nologin",
        [%{"name" => "ivan"}]
      )

    assert code != 0, out
    assert out =~ "refused: ivan is a person's account", out
  end

  test "a service account passes the guard", %{tmp_dir: dir} do
    {out, _} =
      converge(
        dir,
        account("caddy", "/var/lib/caddy"),
        "caddy:x:997:997::/var/lib/caddy:/usr/sbin/nologin",
        [%{"name" => "ivan"}]
      )

    refute out =~ "refused:", out
    assert out =~ "TASK [accounts : The group]", out
  end
end
