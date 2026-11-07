# protects: each loop account gets a login role that can create databases and holds no password, superuser or role creation, and owns a database named for the account, on the loop cluster's socket and port (deployment/FR-249/S2, S3, task 3.4)
defmodule LagrangeHost.LoopHostRolesTest do
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  # A stand-in `community.postgresql` that records the arguments each module call got, so
  # the test reads what the role asks of the cluster without a cluster.
  @module ~S'''
  #!/usr/bin/python
  import json, os
  from ansible.module_utils.basic import AnsibleModule

  def main():
      module = AnsibleModule(argument_spec=dict(
          name=dict(), role_attr_flags=dict(), password=dict(no_log=True), owner=dict(),
          login_unix_socket=dict(), port=dict(type='int'), db=dict(), state=dict(default='present'),
          login_user=dict(), login_host=dict(),
      ))
      with open(os.environ['STUB_LOG'], 'a') as log:
          log.write(json.dumps({'module': os.path.basename(__file__).split('.')[0], **module.params}) + '\n')
      module.exit_json(changed=True)

  main()
  '''

  defp collection(dir) do
    modules =
      Path.join(dir, "collections/ansible_collections/community/postgresql/plugins/modules")

    File.mkdir_p!(modules)

    for name <- ~w(postgresql_user postgresql_db) do
      File.write!(Path.join(modules, name <> ".py"), @module)
    end

    File.write!(
      Path.join(dir, "collections/ansible_collections/community/postgresql/MANIFEST.json"),
      ~s({"collection_info": {"namespace": "community", "name": "postgresql", "version": "0.0.0"}})
    )

    Path.join(dir, "collections")
  end

  defp converge(dir, accounts) do
    File.write!(Path.join(dir, "log"), "")

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_accounts" => Enum.map(accounts, &%{"name" => &1, "repos" => []}),
            "lagrange_db_socket" => "/var/run/postgresql",
            "lagrange_db_clusters" => [%{"name" => "loop", "port" => 5432}]
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "databases",
                "tasks_from" => "loop_roles.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    # `ansible_become=false`: the stand-in modules need no PostgreSQL account to run as.
    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local -e ansible_become=false play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"ANSIBLE_COLLECTIONS_PATH", collection(dir)},
          {"STUB_LOG", Path.join(dir, "log")}
        ]
      )

    calls =
      for line <- File.read!(Path.join(dir, "log")) |> String.split("\n", trim: true),
          do: JSON.decode!(line)

    {out, status, calls}
  end

  describe "deployment/FR-249/S2 and S3" do
    @describetag scenario: "deployment/FR-249/S2"

    test "each account is a login role that creates databases and nothing more, with no password",
         %{tmp_dir: dir} do
      {out, status, calls} = converge(dir, ["dev1", "dev2"])

      assert status == 0, out
      roles = Enum.filter(calls, &(&1["module"] == "postgresql_user"))
      assert Enum.map(roles, & &1["name"]) == ["dev1", "dev2"]

      for role <- roles do
        assert role["role_attr_flags"] == "LOGIN,CREATEDB,NOSUPERUSER,NOCREATEROLE", out
        assert role["password"] == nil, out
        assert role["login_unix_socket"] == "/var/run/postgresql"
        assert role["port"] == 5432
      end
    end

    test "each account owns a database named for it, and no other account's", %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, ["dev1", "dev2"])

      dbs =
        for %{"module" => "postgresql_db"} = call <- calls, do: {call["name"], call["owner"]}

      assert dbs == [{"lagrange_loop_dev1", "dev1"}, {"lagrange_loop_dev2", "dev2"}], out
    end
  end
end
