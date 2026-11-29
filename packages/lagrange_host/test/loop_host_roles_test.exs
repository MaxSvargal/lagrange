# protects: each loop account gets a login role that can create databases and holds no password, superuser or role creation, and owns a database named for the account, on the loop cluster's socket and port (deployment/FR-249/S2, S3, task 3.4); the loop database carries the connection limit the budget counts and the owner an idle_session_timeout (deployment/FR-377); the limit never falls below the open sessions plus the reserve (deployment/FR-379)
defmodule LagrangeHost.LoopHostRolesTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
          login_user=dict(), login_host=dict(), conn_limit=dict(), configuration=dict(type='dict'), query=dict(),
      ))
      with open(os.environ['STUB_LOG'], 'a') as log:
          log.write(json.dumps({'module': os.path.basename(__file__).split('.')[0], **module.params}) + '\n')
      if os.path.basename(__file__).startswith('postgresql_query'):
          module.exit_json(changed=False, query_result=[{'live': int(os.environ.get('STUB_LIVE', '0'))}])
      module.exit_json(changed=True)

  main()
  '''

  defp collection(dir) do
    modules =
      Path.join(dir, "collections/ansible_collections/community/postgresql/plugins/modules")

    File.mkdir_p!(modules)

    for name <- ~w(postgresql_user postgresql_db postgresql_query) do
      File.write!(Path.join(modules, name <> ".py"), @module)
    end

    File.write!(
      Path.join(dir, "collections/ansible_collections/community/postgresql/MANIFEST.json"),
      ~s({"collection_info": {"namespace": "community", "name": "postgresql", "version": "0.0.0"}})
    )

    Path.join(dir, "collections")
  end

  defp converge(dir, owner, vars \\ %{}, live \\ 0) do
    File.write!(Path.join(dir, "log"), "")

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars:
            Map.merge(
              %{
                "lagrange_loop_owner" => %{"name" => owner},
                "lagrange_db_socket" => "/var/run/postgresql",
                "lagrange_db_clusters" => [%{"name" => "loop", "port" => 5432}]
              },
              vars
            ),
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
          {"STUB_LOG", Path.join(dir, "log")},
          {"STUB_LIVE", to_string(live)}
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
      {out, status, calls} = converge(dir, "dev1")

      assert status == 0, out
      roles = Enum.filter(calls, &(&1["module"] == "postgresql_user"))
      assert Enum.map(roles, & &1["name"]) == ["dev1"]

      for role <- roles do
        assert role["role_attr_flags"] == "LOGIN,CREATEDB,NOSUPERUSER,NOCREATEROLE", out
        assert role["password"] == nil, out
        assert role["login_unix_socket"] == "/var/run/postgresql"
        assert role["port"] == 5432
      end
    end

    test "each account owns a database named for it, and no other account's", %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, "dev1")

      dbs =
        for %{"module" => "postgresql_db"} = call <- calls, do: {call["name"], call["owner"]}

      assert dbs == [{"lagrange_loop_dev1", "dev1"}], out
    end
  end

  describe "deployment/FR-377/S1" do
    @describetag scenario: "deployment/FR-377/S1"

    # The dev server's rows: two accounts of 16 turns, two watching repositories and one
    # row without a checkout, which runs no loop.
    @rows %{
      "lagrange_loop_claude_accounts" => [
        %{"name" => "dev1", "turns" => 16},
        %{"name" => "dev2", "user" => "dev2", "turns" => 16}
      ],
      "lagrange_loop_repos" => [
        %{"name" => "lagrange", "watch" => true},
        %{"name" => "resher", "watch" => true},
        %{"name" => "docs", "watch" => true, "checkout" => false},
        %{"name" => "fresh"}
      ]
    }

    test "the loop database's limit is the one the budget counts, and idle sessions close",
         %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, "dev1", @rows)

      [db] = for %{"module" => "postgresql_db"} = call <- calls, do: call
      [role] = for %{"module" => "postgresql_user"} = call <- calls, do: call

      assert db["conn_limit"] == "104", out
      assert db["conn_limit"] == to_string(LagrangeHost.LoopConnections.budget(&@rows[&1]).owner)
      assert role["configuration"] == %{"idle_session_timeout" => "15min"}, out
    end

    test "the owner row's answers replace the default of each watching repository",
         %{tmp_dir: dir} do
      rows = Map.put(@rows, "lagrange_loop_owner", %{"name" => "dev1", "answers" => 6})
      {out, 0, calls} = converge(dir, "dev1", rows)

      [db] = for %{"module" => "postgresql_db"} = call <- calls, do: call
      assert db["conn_limit"] == "112", out
      assert db["conn_limit"] == to_string(LagrangeHost.LoopConnections.budget(&rows[&1]).owner)
    end

    test "a host that declares no rows limits the loop database to one account's share",
         %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, "dev1")

      [db] = for %{"module" => "postgresql_db"} = call <- calls, do: call
      assert db["conn_limit"] == "48", out

      assert db["conn_limit"] ==
               to_string(LagrangeHost.LoopConnections.budget(fn _ -> nil end).owner)
    end
  end

  @rows_104 %{
    "lagrange_loop_claude_accounts" => [
      %{"name" => "dev1", "turns" => 16},
      %{"name" => "dev2", "user" => "dev2", "turns" => 16}
    ],
    "lagrange_loop_repos" => [
      %{"name" => "lagrange", "watch" => true},
      %{"name" => "resher", "watch" => true}
    ]
  }

  describe "deployment/FR-379/S1 and S2" do
    @describetag scenario: "deployment/FR-379/S1"

    # protects: a converge never sets the loop database's limit below its open sessions plus the reserve (deployment/FR-379)
    test "240 live sessions on a database whose computed limit is 104 keep the limit at live plus reserve",
         %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, "dev1", @rows_104, 240)

      [db] = for %{"module" => "postgresql_db"} = call <- calls, do: call
      assert db["conn_limit"] == "260", out
      assert out =~ "will drop to the computed figure on a later converge", out
      assert String.to_integer(db["conn_limit"]) >= 240 + 20

      assert db["conn_limit"] ==
               to_string(LagrangeHost.LoopConnections.budget(&@rows_104[&1], 240).owner)
    end

    test "few live sessions leave the computed limit and print no notice", %{tmp_dir: dir} do
      {out, 0, calls} = converge(dir, "dev1", @rows_104, 10)

      [db] = for %{"module" => "postgresql_db"} = call <- calls, do: call
      assert db["conn_limit"] == "104", out
      refute out =~ "will drop to the computed figure", out
    end
  end
end
