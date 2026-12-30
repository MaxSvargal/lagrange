defmodule LagrangeTestKit.TemplateRolesTest do
  @moduledoc "`testing/FR-1182`: a template built with an owner and an application role."
  # protects: the owner keeps every table, the app role connects with only its grants, each role pair names its own template, and cleanup truncates as the owner

  # Sync: node_global -- it builds templates on the shared server under the role lock
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 600_000

  defmodule Repo do
    use Ecto.Repo, otp_app: :lagrange_test_kit, adapter: Ecto.Adapters.Postgres

    @impl true
    def init(_context, config),
      do:
        {:ok,
         Keyword.merge(config, LagrangeTestKit.Config.get_env(:lagrange_test_kit, __MODULE__, []))}
  end

  setup %{tmp_dir: dir} do
    if System.get_env("DATABASE_URL"), do: flunk("needs the kit's own test server")

    suffix = Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    file = Path.join(dir, "template")
    File.write!(file, "fr1182 #{suffix}")

    names = %{
      owner: "fr1182_owner_#{suffix}",
      app: "fr1182_app_#{suffix}",
      admin: "fr1182_admin_#{suffix}"
    }

    on_exit(fn -> drop_all([file], names) end)
    %{files: [file], names: names}
  end

  describe "testing/FR-1182/S1" do
    @describetag scenario: "testing/FR-1182/S1"

    @tag subject: "testing/FR-1182/S1"
    test "the owner owns the tables, the run connects as the app role, and its write succeeds",
         %{files: files, names: names} do
      run = open(files, owner: names.owner, app: names.app)

      assert owners(run.url) == [names.owner]

      as(run.url, names.app, fn conn ->
        assert %{rows: [[user]]} = Postgrex.query!(conn, "SELECT current_user", [])
        assert user == names.app
        Postgrex.query!(conn, "INSERT INTO shop_items (name) VALUES ('kept')", [])
        assert %{rows: [["kept"]]} = Postgrex.query!(conn, "SELECT name FROM shop_items", [])
      end)
    end
  end

  describe "testing/FR-1182/S2" do
    @describetag scenario: "testing/FR-1182/S2"

    @tag subject: "testing/FR-1182/S2"
    test "the app role cannot alter a table", %{files: files, names: names} do
      run = open(files, owner: names.owner, app: names.app)

      as(run.url, names.app, fn conn ->
        assert {:error, %Postgrex.Error{} = error} =
                 Postgrex.query(conn, "ALTER TABLE shop_items ADD COLUMN extra int", [])

        assert Exception.message(error) =~ "must be owner"
      end)
    end
  end

  describe "testing/FR-1182/S3" do
    @describetag scenario: "testing/FR-1182/S3"

    @tag subject: "testing/FR-1182/S3"
    test "a changed owner builds a template of another name and leaves the first as it was",
         %{files: files, names: names} do
      first = Database.template_name(files, owner: names.owner, app: names.app)
      second = Database.template_name(files, owner: names.admin, app: names.app)

      assert first != second
      assert first != Database.template_name(files, names.app)

      assert Database.template_name(files, owner: names.app, app: names.app) ==
               Database.template_name(files, names.app)

      open(files, owner: names.owner, app: names.app)
      assert template_owner(first) == names.owner

      run = open(files, owner: names.admin, app: names.app)

      assert template_owner(second) == names.admin
      assert template_owner(first) == names.owner
      assert owners(run.url) == [names.admin]
    end
  end

  describe "testing/FR-1182 cleanup" do
    @tag subject: "LagrangeTestKit.DataCase.sweep!/1/as-the-owner"
    test "the cleanup truncates as the owner when the roles differ", %{
      files: files,
      names: names
    } do
      run = open(files, owner: names.owner, app: names.app)
      roles = [owner: names.owner, app: names.app]
      repo = [url: login(run.url, names.app), pool_size: 1]

      LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
        {Database, roles: roles},
        {Repo, repo}
      ])

      start_supervised!({Repo, repo})
      Ecto.Adapters.SQL.query!(Repo, "INSERT INTO shop_items (name) VALUES ('swept')", [])

      LagrangeTestKit.DataCase.sweep!(repo: Repo)

      assert %{rows: [[0]]} =
               Ecto.Adapters.SQL.query!(Repo, "SELECT count(*) FROM shop_items", [])

      Ecto.Adapters.SQL.query!(Repo, "INSERT INTO shop_items (name) VALUES ('again')", [])
      assert %{rows: [[1]]} = Ecto.Adapters.SQL.query!(Repo, "SELECT id FROM shop_items", [])
    end
  end

  defp open(files, roles) do
    {:run, run} =
      Database.open(%{}, "fr1182",
        template: files,
        roles: roles,
        build: fn url ->
          as(url, fn conn ->
            Postgrex.query!(
              conn,
              "CREATE TABLE shop_items (id bigserial PRIMARY KEY, name text NOT NULL)",
              []
            )
          end)
        end
      )

    on_exit(fn -> Database.close(run) end)
    run
  end

  defp owners(url) do
    as(url, fn conn ->
      %{rows: rows} =
        Postgrex.query!(
          conn,
          "SELECT DISTINCT tableowner FROM pg_tables WHERE schemaname = 'public' " <>
            "UNION SELECT DISTINCT sequenceowner FROM pg_sequences WHERE schemaname = 'public'",
          []
        )

      Enum.uniq(List.flatten(rows))
    end)
  end

  defp template_owner(template) do
    as(super_url(), fn conn ->
      %{rows: [[owner]]} =
        Postgrex.query!(
          conn,
          "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname = $1 AND datistemplate",
          [template]
        )

      owner
    end)
  end

  defp drop_all(files, names) do
    as(super_url(), fn conn ->
      pairs = [{names.owner, names.app}, {names.admin, names.app}]

      for {owner, app} <- pairs do
        template = Database.template_name(files, owner: owner, app: app)
        Postgrex.query(conn, ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false), [])
        Postgrex.query!(conn, ~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)), [])
      end

      for role <- [names.app, names.owner, names.admin],
          do: Postgrex.query!(conn, ~s(DROP ROLE IF EXISTS "#{role}"), [])
    end)
  end

  defp super_url do
    {:run, run} = Database.open(%{}, "fr1182_admin")
    Database.close(run)
    URI.to_string(%{URI.parse(run.url) | path: "/postgres"})
  end

  defp login(url, name) do
    uri = URI.parse(url)
    URI.to_string(%{uri | userinfo: "#{name}:#{name}"})
  end

  defp as(url, name, fun), do: as(login(url, name), fun)

  defp as(url, fun) do
    %URI{host: host, port: port, path: "/" <> database, userinfo: userinfo} = uri = URI.parse(url)
    [user, pass] = String.split(userinfo, ":")

    {:ok, conn} =
      Postgrex.start_link(
        [
          hostname: host,
          port: port,
          username: user,
          password: pass,
          database: database,
          pool_size: 1
        ] ++ Database.socket_opts(uri)
      )

    try do
      fun.(conn)
    after
      GenServer.stop(conn)
    end
  end
end
