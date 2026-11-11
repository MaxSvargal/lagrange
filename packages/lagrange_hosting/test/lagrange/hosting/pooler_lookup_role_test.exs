defmodule Lagrange.Hosting.PoolerLookupRoleTest do
  @moduledoc """
  `deployment/FR-218`: the pooler's lookup role and the provisioner role hold the password
  pgbouncer presents for each.

  The tenant cluster is a directory of role files, one per role, holding its password.
  `community.postgresql` is a stub collection over that directory: `postgresql_ping` logs in
  only at the address pgbouncer's `[databases]` line names, and `postgresql_user` records
  each password it sets, as the real module sets one on every run it is allowed to.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.expand("../../../priv/ansible/roles/sandbox_databases", __DIR__)
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @lookup "lagrange_pgbouncer_lookup"
  @port "6543"
  @secret "lookup-test-value-0123456789abcd"
  @provisioner "lagrange_provisioner"
  @provisioner_secret "provisioner-test-value-0123456789"

  @ping """
  import os
  from ansible.module_utils.basic import AnsibleModule

  m = AnsibleModule(argument_spec=dict(login_user=dict(), login_password=dict(no_log=True),
                    login_host=dict(), port=dict(), db=dict()), supports_check_mode=True)
  p = m.params
  role = os.path.join(os.environ['STUB_PG_ROLES'], p['login_user'])
  ok = (p['login_host'], str(p['port'])) == ('127.0.0.1', os.environ['STUB_PG_PORT']) \\
      and os.path.exists(role) and open(role).read() == p['login_password']
  m.exit_json(changed=False, is_available=ok)
  """

  @user """
  import os
  from ansible.module_utils.basic import AnsibleModule

  m = AnsibleModule(argument_spec=dict(name=dict(), password=dict(no_log=True),
                    no_password_changes=dict(type='bool', default=False), role_attr_flags=dict(),
                    login_unix_socket=dict(), port=dict(), db=dict()), supports_check_mode=True)
  p = m.params
  role = os.path.join(os.environ['STUB_PG_ROLES'], p['name'])
  sets = p['password'] is not None and (not os.path.exists(role) or not p['no_password_changes'])
  if sets:
      with open(os.environ['STUB_PG_LOG'], 'a') as log:
          log.write('set ' + p['name'] + '\\n')
      if not os.environ.get('STUB_PG_FROZEN'):
          with open(role, 'w') as f:
              f.write(p['password'])
  m.exit_json(changed=sets)
  """

  @query """
  from ansible.module_utils.basic import AnsibleModule

  m = AnsibleModule(argument_spec=dict(query=dict(), named_args=dict(type='dict'),
                    login_unix_socket=dict(), port=dict(), db=dict()), supports_check_mode=True)
  m.exit_json(changed=False, rowcount=0, query_result=[{'grants': 'true 0 false'}])
  """

  defp host(dir, cluster) do
    modules =
      Path.join(dir, "collections/ansible_collections/community/postgresql/plugins/modules")

    File.mkdir_p!(modules)
    File.write!(Path.join(modules, "postgresql_ping.py"), @ping)
    File.write!(Path.join(modules, "postgresql_user.py"), @user)
    File.write!(Path.join(modules, "postgresql_query.py"), @query)

    File.mkdir_p!(Path.join(dir, "secrets"))
    File.write!(Path.join(dir, "secrets/pgbouncer_lookup.password"), @secret <> "\n")

    File.write!(
      Path.join(dir, "secrets/tenant_provisioner.password"),
      @provisioner_secret <> "\n"
    )

    File.mkdir_p!(roles(dir))

    for {role, password} <- Map.merge(%{@provisioner => @provisioner_secret}, cluster),
        do: File.write!(Path.join(roles(dir), role), password)

    File.write!(log(dir), "")
  end

  defp converge(dir, flags \\ [], env \\ []) do
    File.write!(Path.join(dir, "host.yml"), """
    ansible_become: false
    ansible_python_interpreter: "{{ ansible_playbook_python }}"
    lagrange_product: shop
    lagrange_secrets_dir: #{dir}/secrets
    lagrange_provisioner_secret: #{dir}/secrets/tenant_provisioner.password
    lagrange_db_socket: #{dir}
    lagrange_tenant_pool_port: "#{@port}"
    """)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{@role}/defaults/main.yml
        - host.yml
      tasks:
        - ansible.builtin.import_tasks: #{@role}/tasks/provisioner.yml
        - ansible.builtin.import_tasks: #{@role}/tasks/pgbouncer_lookup.yml
        - ansible.builtin.slurp:
            src: "{{ item }}"
          loop: ["{{ lagrange_provisioner_secret }}", "{{ lagrange_pgb_lookup_secret }}"]
          register: lagrange_pgb_passwords
          no_log: true
          check_mode: false
        - ansible.builtin.template:
            src: #{@role}/templates/userlist.txt.j2
            dest: #{dir}/userlist.txt
          changed_when: false
          check_mode: false
          no_log: true
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++ flags,
        cd: dir,
        stderr_to_stdout: true,
        env:
          [
            {"ANSIBLE_NOCOLOR", "1"},
            {"ANSIBLE_COLLECTIONS_PATH", Path.join(dir, "collections")},
            {"PYTHONDONTWRITEBYTECODE", "1"},
            {"STUB_PG_ROLES", roles(dir)},
            {"STUB_PG_LOG", log(dir)},
            {"STUB_PG_PORT", @port}
          ] ++ env
      )

    refute out =~ @secret, "a password reached the converge's output"
    refute out =~ @provisioner_secret, "a password reached the converge's output"
    {out, status}
  end

  defp roles(dir), do: Path.join(dir, "cluster")
  defp log(dir), do: Path.join(dir, "cluster.log")
  defp sets(dir), do: dir |> log() |> File.read!() |> String.split("\n", trim: true)
  defp held(dir, role), do: File.read!(Path.join(roles(dir), role))

  defp presented(dir, role) do
    [_, value] = Regex.run(~r/^"#{role}" "(.*)"$/m, File.read!(Path.join(dir, "userlist.txt")))
    value
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  describe "deployment/FR-218/S1" do
    @describetag scenario: "deployment/FR-218/S1"

    @tag subject: "deployment/FR-218/S1"
    test "a lookup role holding the secret file's newline is repaired to what pgbouncer presents",
         %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret <> "\n"})

      {out, status} = converge(dir)

      assert status == 0, out
      assert sets(dir) == ["set #{@lookup}"]
      assert held(dir, @lookup) == presented(dir, @lookup)
      assert held(dir, @lookup) == @secret
    end

    @tag subject: "deployment/FR-218/S1/a-new-role-takes-the-trimmed-value"
    test "a new lookup role takes the value pgbouncer presents", %{tmp_dir: dir} do
      host(dir, %{})

      {out, status} = converge(dir)

      assert status == 0, out
      assert held(dir, @lookup) == presented(dir, @lookup)
    end

    @tag subject: "deployment/FR-218/S1/the-provisioner-is-repaired-too"
    test "a provisioner role holding the secret file's newline is repaired to what pgbouncer presents",
         %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret, @provisioner => @provisioner_secret <> "\n"})

      {out, status} = converge(dir)

      assert status == 0, out
      assert sets(dir) == ["set #{@provisioner}"]
      assert held(dir, @provisioner) == presented(dir, @provisioner)
      assert held(dir, @provisioner) == @provisioner_secret
    end
  end

  describe "deployment/FR-218/S2" do
    @describetag scenario: "deployment/FR-218/S2"

    @tag subject: "deployment/FR-218/S2"
    test "a converge after the repair changes nothing and sets no password", %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret <> "\n"})
      {out, 0} = converge(dir)
      assert changed(out) == 2

      {out, status} = converge(dir)

      assert status == 0, out
      assert changed(out) == 0
      assert sets(dir) == ["set #{@lookup}"]
    end

    @tag subject: "deployment/FR-218/S2/the-provisioner-is-left-alone-after"
    test "a converge after the provisioner's repair changes nothing and sets no password",
         %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret, @provisioner => @provisioner_secret <> "\n"})
      {out, 0} = converge(dir)
      assert changed(out) == 2

      {out, status} = converge(dir)

      assert status == 0, out
      assert changed(out) == 0
      assert sets(dir) == ["set #{@provisioner}"]
    end

    @tag subject: "deployment/FR-218/S2/check-reports-the-repair"
    test "--check reports the pending repair and leaves the role as it is", %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret <> "\n"})

      {out, status} = converge(dir, ["--check"])

      assert status == 0, out
      assert changed(out) == 1
      assert sets(dir) == []
      assert held(dir, @lookup) == @secret <> "\n"
    end
  end

  describe "deployment/FR-218/S3" do
    @describetag scenario: "deployment/FR-218/S3"

    @tag subject: "deployment/FR-218/S3"
    test "the converge fails while the lookup role still cannot log in", %{tmp_dir: dir} do
      host(dir, %{@lookup => @secret <> "\n"})

      {out, status} = converge(dir, [], [{"STUB_PG_FROZEN", "1"}])

      refute status == 0, out

      assert out =~
               ~r/TASK \[Read-back, it logs in where pgbouncer does, with what pgbouncer presents, as #{@lookup}\] \**\nfatal:/

      assert out =~ "#{@lookup} cannot log in at 127.0.0.1:#{@port}"
    end
  end
end
