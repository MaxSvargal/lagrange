defmodule LagrangeHost.MigratorEnvTest do
  @moduledoc "The release setup units migrate as the migrator role once its switch is on."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @platform Path.join(LagrangeHost.package_roles(), "platform")
  @template Path.join(@platform, "templates/migrator.env.j2")
  @tasks Path.join(@platform, "tasks/platform_db.yml")

  defp render(dir, password) do
    dest = Path.join(dir, "migrator.env")
    vars = JSON.encode!(%{lagrange_secret_values: %{PLATFORM_DB_MIGRATOR_PASSWORD: password}})

    {out, status} =
      System.cmd(
        @render,
        [@template, dest, "@" <> Path.join(@platform, "defaults/main.yml")] ++
          ["lagrange_product=shop", "lagrange_platform_pg_port=5433", vars],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp task(name) do
    @tasks
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] =~ name))
  end

  test "DATABASE_URL carries a password an env file and a URL both mangle", %{tmp_dir: dir} do
    password = ~S(a/b+c=d:e@f#g%h$i'j"k\l m)

    assert [url] =
             dir
             |> render(password)
             |> String.split("\n", trim: true)
             |> Enum.filter(&String.starts_with?(&1, "DATABASE_URL="))
             |> Enum.map(&String.trim_leading(&1, "DATABASE_URL="))

    assert url =~ ~r/\A[A-Za-z0-9_.~%:@\/-]+\z/

    uri = URI.parse(url)
    [user, encoded] = String.split(uri.userinfo, ":")

    assert uri.scheme == "ecto"
    assert user == "shop_app_migrator"
    assert URI.decode(encoded) == password
    assert uri.host == "127.0.0.1"
    assert uri.port == 5433
    assert uri.path == "/shop_prod"
  end

  test "the runtime reads DATABASE_URL, so the file names nothing else", %{tmp_dir: dir} do
    refute render(dir, "secret") =~ ~r/_DB_(USER|PASSWORD)=/
  end

  test "the file stays private and exists only while the switch is on" do
    write = task("migrator's credential")

    assert write["ansible.builtin.template"]["src"] == "migrator.env.j2"
    assert write["ansible.builtin.template"]["mode"] == "0600"
    assert write["no_log"] == true
    assert write["when"] == "lagrange_platform_migrator_on"

    remove = task("No migrator credential")
    assert remove["ansible.builtin.file"]["state"] == "absent"
    assert remove["when"] == "not lagrange_platform_migrator_on"
  end

  test "handing the database over keeps the app role's CONNECT" do
    check = task("CONNECT list")["community.postgresql.postgresql_query"]["query"]

    assert check =~ "NOT has_database_privilege(%(app)s"
    assert check =~ "NOT has_database_privilege(%(system)s"
  end

  test "the migrator takes every object of the app role, not only its tables" do
    assert task("owns every object")["community.postgresql.postgresql_query"]["query"] =~
             ~s(REASSIGN OWNED BY "{{ lagrange_platform_db_user }}")

    assert task("Relations not owned")["community.postgresql.postgresql_query"]["query"] =~
             "pg_shdepend"
  end
end
