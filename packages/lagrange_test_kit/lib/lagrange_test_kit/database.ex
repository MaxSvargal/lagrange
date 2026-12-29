defmodule LagrangeTestKit.Database do
  @moduledoc """
  A suite's database (`testing/FR-019`, `testing/FR-020`, `testing/FR-063`, `testing/FR-906`).

  With no server named, one tuned PostgreSQL per machine runs as the
  `lagrange-test-pg` container: data on tmpfs, durability off, and it stops
  itself after `LAGRANGE_TEST_PG_IDLE_MINUTES` minutes with no client, 30 when
  unset and never at `0` (`testing/FR-1498`). A run that finds it refusing connections
  for lack of space with no client connected starts a new one (`testing/FR-12196`). A template, named by
  `template_name/1` over the files that define it, is built once under an
  advisory lock; each run clones it with `STRATEGY FILE_COPY` and drops the
  clone at the end. Every run first drops the databases of runs whose OS
  process is gone, whose run lock is free and to which no backend is
  connected, templates unused for three hours but the three last used, and what a
  killed template build left. The run lock, `hashtext` of
  `lagrange_test_<pid>_<suffix>`, is held on the run's server connection from
  before its `CREATE DATABASE` to its end: a pid from another account or PID
  namespace reads as gone while its run lives.
  `LAGRANGE_TEST_FRESH_SERVER=1` gives a run a server of its own, at a sixth
  of the Docker VM up to 1.5 GB of tmpfs and 128 MB of shared memory, where
  the shared one takes half up to 8 GB and 256 MB (`testing/FR-906`). A run
  claims a free pooled server of the account (`USER`) of its size before it
  starts one, holds it under an advisory lock, and at its end drops its
  databases and returns the server with its templates; a pooled server idle for
  30 minutes stops, and one returned to a pool over `LAGRANGE_TEST_SERVER_POOL`
  servers, 2 when unset, is removed (`testing/FR-1498`). Role
  setup holds the role lock (`testing/FR-292`). The role a suite connects as is part of
  its template's name (`testing/FR-921`), so two roles on one server get two templates.
  With `roles: [owner: o, app: a]` the migrations run as the owner, which keeps every
  table and sequence, the application role holds only its grants, and both names are
  part of the template's name (`testing/FR-1182`).
  On Linux a server's socket directory is a host directory (`socket_dir/1`),
  and a run reaches the server through its Unix socket, the URL's `socket`
  parameter, when the socket answers; else over the published TCP port
  (`testing/FR-9172`). Where Docker does not answer, the server is the installed
  PostgreSQL of the image's major version (`testing/FR-12209`).
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.NativeServer

  @shared_name "lagrange-test-pg"
  @server_label "lagrange.test.server"
  @owner_label "lagrange.test.owner"
  @pool_label "lagrange.test.pool"
  @account_label "lagrange.test.account"
  @pool_lock "lagrange_test_pool"
  @pool_size 2
  @old_server_label "axonn.test.server"
  @old_owner_label "axonn.test.owner"
  @old_worktree_label "axonn.worktree"
  @run_prefix "lagrange_test_"
  @old_run_prefix "axonn_test_"
  @template_prefix "lagrange_tpl_"
  @old_template_prefix "axonn_tpl_"
  @role_lock "lagrange_test_roles"
  @template_idle_seconds 3 * 3600
  @templates_kept 3
  @template_red "the test template does not build"
  @template_lost "the test template build lost its database"
  @migration ~r{[\w./-]*priv/repo/\w*migrations/\d+_\w+\.exs}
  @idle_minutes 30
  @gb 1024 * 1024 * 1024
  @settings [
    "fsync=off",
    "synchronous_commit=off",
    "full_page_writes=off",
    "max_connections=1000",
    "shared_buffers=256MB"
  ]

  @tenant_columns ~w(tenant_id owner_ref tenant_ref)
  @tenant_tables """
  SELECT c.table_name, c.column_name FROM information_schema.columns c
  JOIN information_schema.tables t USING (table_schema, table_name)
  WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE' AND c.column_name = ANY($1)
  """

  @type run :: %{url: String.t(), database: String.t(), server: map()}

  @doc """
  The URL a suite named `name` uses: `DATABASE_URL` as it is, `name` on the
  `LAGRANGE_DB_HOST` server, or a run database on the test server (`open/3`).
  """
  @spec url_for(map(), String.t(), keyword()) :: String.t()
  def url_for(env, name, opts \\ []) do
    case open(env, name, opts) do
      {:named, url} -> url
      {:run, run} -> run.url
    end
  end

  @doc "The `max_connections` every test server starts with."
  def max_connections do
    Enum.find_value(@settings, fn setting ->
      with "max_connections=" <> count <- setting, do: String.to_integer(count), else: (_ -> nil)
    end)
  end

  @doc "The line a run stops with when there is no server and nothing to start one with."
  @spec unavailable() :: String.t()
  def unavailable do
    "no test database: start Docker, or install PostgreSQL in the major version services.env " <>
      "pins, so the test kit can start one, or set DATABASE_URL (or LAGRANGE_DB_HOST) to a PostgreSQL server you run"
  end

  @doc """
  The server image a run starts: `LAGRANGE_POSTGRES_IMAGE` in `env`,
  else the same key of the service pin
  (`LagrangeTestKit.ServicePin.read/1`). Raises naming both when neither exists.
  """
  @spec image(map(), Path.t(), Path.t() | nil) :: String.t()
  def image(
        env \\ System.get_env(),
        dir \\ File.cwd!(),
        framework \\ LagrangeTestKit.ServicePin.framework()
      ) do
    case env["LAGRANGE_POSTGRES_IMAGE"] ||
           LagrangeTestKit.ServicePin.read(dir, framework)["LAGRANGE_POSTGRES_IMAGE"] do
      image when is_binary(image) ->
        image

      nil ->
        raise "no test database image: set LAGRANGE_POSTGRES_IMAGE, or add " <>
                "LAGRANGE_POSTGRES_IMAGE to a services.env " <>
                "at or above #{Path.expand(dir)}"
    end
  end

  @doc """
  `{:named, url}` when `env` names a server, otherwise `{:run, run}`: a
  database cloned for this run on the shared server, or on one of its own
  with `own: true` or `LAGRANGE_TEST_FRESH_SERVER=1`. Options: `template:`, the
  files whose contents name the template; `role:`, the role the suite connects as, which
  names it too; `world:`, a world's digest, which names it too; `roles:`, an owner and an application role in its place (`roles/1`);
  `grants:`, a `{module, function}` given the template's URL and the two role names that
  grants the application role its privileges in place of `grant/3`; `build:`, a function
  given the template's URL that creates and fills it; `live:`, a function returning
  the templates not to drop however old. `roles:` and `grants:` are read from
  `config :lagrange_test_kit, LagrangeTestKit.Database` when the call names none.
  """
  @spec open(map(), String.t(), keyword()) :: {:named, String.t()} | {:run, run()}
  def open(env, name, opts \\ []) do
    opts = Keyword.merge(Keyword.take(config(), [:roles, :grants]), opts)

    cond do
      url = env["DATABASE_URL"] ->
        {:named, url}

      host = env["LAGRANGE_DB_HOST"] ->
        {:named, named_url(env, host, name)}

      true ->
        native = native_bin!()

        roles = roles(opts[:roles])

        template =
          if opts[:build],
            do:
              template_name(
                Keyword.get(opts, :template, []),
                opts[:roles] || opts[:role],
                opts[:world]
              )

        build = opts[:build] && two_roles(opts[:build], roles, opts[:grants])
        live = Keyword.get(opts, :live, fn -> MapSet.new([template]) end)
        if native, do: sweep(native_probe(), live), else: reap(live)
        own? = Keyword.get(opts, :own, env["LAGRANGE_TEST_FRESH_SERVER"] == "1")

        restart =
          case {native, own?} do
            {nil, true} -> fn -> own_server(env) end
            {nil, false} -> fn -> shared_server(env) end
            {bin, true} -> fn -> own_native(bin) end
            {bin, false} -> fn -> shared_native(bin, env) end
          end

        server = restart.()
        {server, database} = clone_with_retry(server, template, build, name, restart, roles)
        {:run, %{url: url(server, database), database: database, server: server}}
    end
  end

  defp shared_native(bin, env) do
    with :error <- native_probe() do
      native = NativeServer.start_shared(bin, @settings, idle: idle_minutes([], env))
      native_server(native) || not_accepting!(@shared_name)
    end
  end

  defp own_native(bin) do
    native = NativeServer.start(bin, @settings)
    server = native_server(native) || not_accepting!(@shared_name)
    Map.put(server, :own_native, {bin, native})
  end

  defp native_probe do
    with {:ok, native} <- NativeServer.shared(), do: native_server(native) || :error
  end

  defp native_server(%{port: port}) do
    with {:ok, conn} <- connect(port),
         do: %{id: nil, port: port, conn: conn, socket: nil},
         else: (_ -> nil)
  end

  @doc """
  Drops a run's database. A server of its own goes back to the pool with its templates, or
  is removed when the account's pool holds more than its size.
  """
  @spec close(run()) :: :ok
  def close(%{server: %{pool: pool} = server}) do
    clear(server)
    stop_conn(server)
    if length(pooled(pool.account)) > pool.size, do: remove_server(server.id)
    :ok
  end

  def close(%{server: %{own_native: {bin, native}} = server}) do
    stop_conn(server)
    NativeServer.stop(bin, native)
  end

  def close(%{server: server, database: database}) do
    drop_run_database(server, database)
    stop_conn(server)
    :ok
  end

  @doc """
  A `build:` that runs `mix args` in `dir` with the template's server and
  name in `LAGRANGE_DB_*` and `LAGRANGE_TEST_DB_*`, plus `env`.
  """
  @spec mix_build(Path.t(), [String.t()], [{String.t(), String.t()}]) :: (String.t() -> :ok)
  def mix_build(dir, args, env \\ []) do
    fn url ->
      %URI{port: port, path: "/" <> database} = URI.parse(url)
      port = to_string(port)

      env =
        [
          {"MIX_ENV", "test"}
        ] ++
          [
            {"LAGRANGE_DB_HOST", "localhost"},
            {"LAGRANGE_DB_PORT", port},
            {"LAGRANGE_DB_SUPERUSER", "postgres"},
            {"LAGRANGE_DB_SUPERPASS", "postgres"},
            {"LAGRANGE_TEST_DB_HOST", "localhost"},
            {"LAGRANGE_TEST_DB_PORT", port},
            {"LAGRANGE_TEST_DB_NAME", database}
          ] ++ env

      {out, status} = System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true)
      IO.write(out)
      if status != 0, do: raise(build_error(out))
      :ok
    end
  end

  @doc """
  The template a set of files names: `lagrange_tpl_` and the first 16 hex of
  sha256 over the server image, the role the suite connects as, and each file's name and
  contents, sorted. A missing file counts as empty. Given `roles:` (`roles/1`), the owner's
  and the application role's names both count; one name given twice counts as that role.
  A world's digest (`LagrangeTestKit.World.digest/1`) counts when given.
  """
  @spec template_name([Path.t()], String.t() | keyword() | nil, String.t() | nil) :: String.t()
  def template_name(files, role \\ nil, world \\ nil) do
    digest =
      files
      |> Enum.map(&{Path.basename(&1), read_or_empty(&1)})
      |> Enum.sort()
      |> Enum.map(fn {name, contents} -> [name, 0, contents, 0] end)
      |> then(&sha256([image(), 0, role_digest(role), world_digest(world) | &1]))

    @template_prefix <> binary_part(digest, 0, 16)
  end

  defp role_digest(role) when is_list(role) do
    case roles(role) do
      nil -> role_digest(name(Keyword.fetch!(role, :app)))
      roles -> ["roles", 0, roles.owner[:username], 0, roles.app[:username], 0]
    end
  end

  defp role_digest(role), do: [to_string(role), 0]

  defp world_digest(nil), do: []
  defp world_digest(world), do: ["world", 0, world, 0]

  @doc """
  `roles:` as the owner's and the application role's connection, or `nil` when it names
  one role. Each of `owner:` and `app:` is a role name, whose password is the name, or
  `[username:, password:]`.
  """
  @spec roles(keyword() | nil) :: %{owner: keyword(), app: keyword()} | nil
  def roles(nil), do: nil

  def roles(roles) when is_list(roles) do
    owner = login(Keyword.fetch!(roles, :owner))
    app = login(Keyword.fetch!(roles, :app))
    if owner[:username] != app[:username], do: %{owner: owner, app: app}
  end

  defp login(name) when is_binary(name), do: [username: name, password: name]
  defp login(role) when is_list(role), do: Keyword.take(role, [:username, :password])

  defp name(role), do: login(role)[:username]

  @doc false
  @spec owner_role() :: String.t() | nil
  def owner_role, do: owner()[:username]

  @doc false
  @spec owner() :: keyword() | nil
  def owner do
    case roles(config()[:roles]) do
      nil -> nil
      roles -> roles.owner
    end
  end

  @doc """
  The application role's default privileges in the database `url` names, as the
  superuser there: read and write every public table, use every public sequence, and the
  same on what `owner` creates later. No ownership and no `TRUNCATE`.
  """
  @spec grant(String.t(), String.t(), String.t()) :: :ok
  def grant(url, owner, app) do
    with_url(url, fn conn ->
      for sql <- [
            ~s(GRANT USAGE ON SCHEMA public TO "#{app}"),
            ~s(GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO "#{app}"),
            ~s(GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO "#{app}"),
            ~s(ALTER DEFAULT PRIVILEGES FOR ROLE "#{owner}" IN SCHEMA public ) <>
              ~s(GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO "#{app}"),
            ~s(ALTER DEFAULT PRIVILEGES FOR ROLE "#{owner}" IN SCHEMA public ) <>
              ~s(GRANT USAGE, SELECT ON SEQUENCES TO "#{app}")
          ],
          do: Postgrex.query!(conn, sql, [])
    end)

    :ok
  end

  @doc false
  def owner_query!(repo, sql) do
    case owner() do
      nil ->
        Ecto.Adapters.SQL.query!(repo, sql, [])

      owner ->
        repo |> login_to(owner) |> with_conn(&Postgrex.query!(&1, sql, [], timeout: :infinity))
    end
  end

  # ⚠️ The pool's default queue bounds drop a cleanup behind a slow connect of a loaded host.
  defp login_to(repo, role) do
    repo.config()
    |> Keyword.take([:hostname, :port, :database, :socket_dir, :socket, :ssl])
    |> Keyword.merge(Keyword.take(role, [:username, :password]))
    |> Keyword.merge(queue_target: 60_000, queue_interval: 60_000)
  end

  defp two_roles(build, nil, _grants), do: build

  defp two_roles(build, roles, grants) do
    owner = roles.owner[:username]
    app = roles.app[:username]

    fn url ->
      uri = URI.parse(url)
      "/" <> database = uri.path
      maintenance = URI.to_string(%{uri | path: "/postgres"})

      with_url(maintenance, fn conn ->
        Enum.each([roles.owner, roles.app], &upsert_role(conn, &1))
        Postgrex.query!(conn, ~s(CREATE DATABASE "#{database}" OWNER "#{owner}"), [])
      end)

      build.(with_login(url, roles.owner))

      with_url(maintenance, fn conn ->
        Enum.each([roles.owner, roles.app], &upsert_role(conn, &1))
      end)

      case grants do
        {module, function} -> apply(module, function, [url, owner, app])
        nil -> grant(url, owner, app)
      end

      :ok
    end
  end

  defp upsert_role(conn, role) do
    name = role[:username]
    secret = String.replace(to_string(role[:password]), "'", "''")
    attrs = "LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS PASSWORD '#{secret}'"

    Postgrex.query!(
      conn,
      """
      DO $$ BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '#{name}') THEN
          ALTER ROLE "#{name}" #{attrs};
        ELSE
          CREATE ROLE "#{name}" #{attrs};
        END IF;
      END $$
      """,
      []
    )
  end

  defp with_login(url, role) do
    uri = URI.parse(url)
    URI.to_string(%{uri | userinfo: "#{role[:username]}:#{role[:password]}"})
  end

  defp with_url(url, fun) do
    uri = URI.parse(url)
    %URI{host: host, port: port, path: "/" <> database, userinfo: userinfo} = uri
    [username, password] = String.split(userinfo, ":", parts: 2)

    with_conn(
      [hostname: host, port: port, username: username, password: password, database: database] ++
        socket_opts(uri),
      fun
    )
  end

  defp with_conn(opts, fun) do
    {:ok, _} = Application.ensure_all_started(:postgrex)
    {:ok, conn} = Postgrex.start_link(Keyword.put(opts, :pool_size, 1))

    try do
      fun.(conn)
    after
      GenServer.stop(conn)
    end
  end

  defp config, do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, __MODULE__, [])

  @doc """
  A tenant id for a test whose transactions commit (`testing/FR-083`), new
  or one the test already created. When the test ends, `delete_tenant!/2`
  runs for it.
  """
  def committing_tenant(repo, tenant_id \\ Ecto.UUID.generate()) do
    {:ok, _} = Agent.start(fn -> [] end, name: {:global, {__MODULE__, tenant_id}})
    ExUnit.Callbacks.on_exit(fn -> delete_tenant!(repo, tenant_id) end)
    tenant_id
  end

  @job_events [[:oban, :engine, :insert_job, :stop], [:oban, :engine, :insert_all_jobs, :stop]]

  @doc false
  def committing_jobs(repo) do
    if Code.ensure_loaded?(Oban) do
      owner = self()
      {:ok, holder} = Agent.start(fn -> [] end)

      :ok =
        :telemetry.attach_many(
          {__MODULE__, :jobs, owner},
          @job_events,
          &__MODULE__.record_jobs/4,
          %{owner: owner, holder: holder}
        )

      ExUnit.Callbacks.on_exit(fn -> delete_jobs!(repo, owner) end)
    end

    :ok
  end

  @doc false
  def record_jobs(_event, _measurements, meta, %{owner: owner, holder: holder}) do
    ids =
      for %{id: id, conflict?: false} <- List.wrap(meta[:job] || meta[:jobs]),
          is_integer(id),
          do: id

    if ids != [] and owner in [self() | Process.get(:"$callers", [])] do
      table = ~s|"#{meta.conf.prefix}"."oban_jobs"|

      try do
        Agent.update(holder, &[{table, ids} | &1])
      catch
        :exit, _ -> :ok
      end
    end

    :ok
  end

  @doc false
  def delete_jobs!(repo, owner \\ self()) do
    handler = {__MODULE__, :jobs, owner}

    case Enum.find(:telemetry.list_handlers(hd(@job_events)), &(&1.id == handler)) do
      nil ->
        :ok

      %{config: %{holder: holder}} ->
        :telemetry.detach(handler)
        recorded = Agent.get(holder, & &1)
        Agent.stop(holder)

        fn ->
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo, sandbox: false)

          delete_in_order!(
            repo,
            for({table, ids} <- recorded, do: {"DELETE FROM #{table} WHERE id = ANY($1)", [ids]})
          )
        end
        |> Task.async()
        |> Task.await(:infinity)
    end
  end

  @doc "Records a committed row of `table` that carries no tenant column, deleted with `tenant_id`."
  def committed(tenant_id, table, id) do
    Agent.update({:global, {__MODULE__, tenant_id}}, &[{table, to_string(id)} | &1])
  end

  @doc """
  Deletes every row of `repo` whose #{Enum.join(@tenant_columns, ", ")} is
  `tenant_id`, then its row of `tenant_table/0` and the rows recorded with
  `committed/3`, retrying a delete a
  foreign key holds until the rows referring to it are gone.

  With `cleanup: [username: u, password: p, rows: [sql]]` in
  `config :lagrange_test_kit, LagrangeTestKit.Database` the delete runs as that
  superuser past triggers and foreign keys, in one transaction, after each
  statement of `rows:`, whose `$1` is the `text[]` of tenant ids: the rows
  without a tenant column (`testing/FR-2190`).
  """
  def delete_tenant!(repo, tenant_id) do
    recorded =
      case GenServer.whereis({:global, {__MODULE__, tenant_id}}) do
        nil -> []
        holder -> Agent.get(holder, & &1) |> tap(fn _ -> Agent.stop(holder) end)
      end

    case config()[:cleanup] do
      nil ->
        delete_as_repo!(repo, tenant_id, recorded)

      role ->
        repo |> login_to(role) |> with_conn(&purge!(&1, [tenant_id], recorded))
        :ok
    end
  end

  @sweep_lock "lagrange_test_sweep"

  @doc """
  Deletes every tenant a killed run left in the database of `repo`, as
  `delete_tenant!/2` does with `cleanup:`: the count of rows, or `:busy` while
  another run that swept is alive (`testing/FR-2190`). Call it once, before the
  first test: the run lock is held by a connection linked to the caller, and a
  run that starts meanwhile waits until the sweep has ended.
  """
  @spec sweep_tenants!(module()) :: non_neg_integer() | :busy
  def sweep_tenants!(repo) do
    database = repo.config()[:database]

    if !String.contains?(database, "test"),
      do: raise(ArgumentError, "#{database} is no test database: its tenants are not swept")

    {:ok, _} = Application.ensure_all_started(:postgrex)

    {:ok, conn} =
      repo
      |> login_to(Keyword.fetch!(config(), :cleanup))
      |> Keyword.put(:pool_size, 1)
      |> Postgrex.start_link()

    lock = &Postgrex.query!(conn, "SELECT #{&1}(hashtext($1))", [&2], timeout: 120_000).rows
    lock.("pg_advisory_lock", @sweep_lock <> "_gate")

    swept =
      if lock.("pg_try_advisory_lock", @sweep_lock) == [[true]],
        do: purge!(conn, left(conn), []),
        else: :busy

    lock.("pg_advisory_unlock", @sweep_lock <> "_gate")
    swept
  end

  defp left(conn) do
    ids =
      Enum.map_join(
        [{tenant_table(), "id"} | tenant_tables(conn)],
        " UNION ",
        fn {table, column} -> ~s|SELECT "#{column}"::text AS id FROM "#{table}"| end
      )

    sql = "SELECT coalesce(array_agg(id), '{}') FROM (#{ids}) t WHERE id IS NOT NULL"
    [[ids]] = Postgrex.query!(conn, sql, [], timeout: :infinity).rows
    ids
  end

  # A purge another connection's writer deadlocks with is rolled back whole and runs once more.
  defp purge!(conn, ids, recorded, tries \\ 2) do
    {:ok, count} =
      Postgrex.transaction(
        conn,
        fn tx ->
          Postgrex.query!(tx, "SET LOCAL session_replication_role = replica", [])
          tables = tenant_tables(tx) ++ [{tenant_table(), "id"}]

          statements =
            for(sql <- config()[:cleanup][:rows] || [], do: {sql, ids}) ++
              for({table, column} <- tables, do: {delete(table, column), ids}) ++
              for {table, id} <- recorded, do: {delete(table, "id"), [id]}

          Enum.sum_by(statements, fn {sql, ids} ->
            Postgrex.query!(tx, sql, [ids], timeout: :infinity).num_rows
          end)
        end,
        timeout: :infinity
      )

    count
  rescue
    error in Postgrex.Error ->
      if tries > 1 and error.postgres[:code] == :deadlock_detected,
        do: purge!(conn, ids, recorded, tries - 1),
        else: reraise(error, __STACKTRACE__)
  end

  defp delete(table, column), do: ~s|DELETE FROM "#{table}" WHERE "#{column}"::text = ANY($1)|

  defp delete_as_repo!(repo, tenant_id, recorded) do
    fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo, sandbox: false)

      tenant_rows =
        for {table, column} <- tenant_tables(repo),
            do: {delete(table, column), [[tenant_id]]}

      keyed =
        for {table, id} <- [{tenant_table(), tenant_id} | recorded],
            do: {delete(table, "id"), [[id]]}

      delete_in_order!(repo, tenant_rows ++ keyed)
    end
    |> Task.async()
    |> Task.await(:infinity)
  end

  @doc """
  The table of the tenant rows: `tenant_table:` of
  `config :lagrange_test_kit, LagrangeTestKit.Database`, default `"tenants"`
  (`testing/FR-2190`).
  """
  @spec tenant_table() :: String.t()
  def tenant_table, do: config()[:tenant_table] || "tenants"

  @doc false
  @spec tenant_tables(module() | Postgrex.conn()) :: [{String.t(), String.t()}]
  def tenant_tables(repo) do
    query = if is_atom(repo), do: &repo.query!/2, else: &Postgrex.query!(repo, &1, &2)
    for [table, column] <- query.(@tenant_tables, [@tenant_columns]).rows, do: {table, column}
  end

  defp delete_in_order!(_repo, []), do: :ok

  defp delete_in_order!(repo, statements) do
    blocked = Enum.reject(statements, &deleted?(repo, &1))

    if length(blocked) == length(statements),
      do:
        raise(
          "rows a foreign key holds outside the tenant: #{inspect(Enum.map(blocked, &elem(&1, 0)))}"
        )

    delete_in_order!(repo, blocked)
  end

  # ⚠️ No query deadline: a row another test's open sandbox transaction locked
  # frees only when that test ends, and the repo's 15 s deadline failed the
  # cleanup under load though nothing was wrong.
  defp deleted?(repo, {sql, params}) do
    case Ecto.Adapters.SQL.query(repo, sql, params, timeout: :infinity) do
      {:ok, _} -> true
      {:error, %Postgrex.Error{postgres: %{code: :foreign_key_violation}}} -> false
      {:error, %Postgrex.Error{postgres: %{code: :undefined_table}}} -> true
      {:error, error} -> raise error
    end
  end

  defp named_url(env, host, name) do
    user = env["LAGRANGE_DB_SUPERUSER"] || "postgres"
    pass = env["LAGRANGE_DB_SUPERPASS"] || "postgres"
    port = env["LAGRANGE_TEST_DB_PORT"] || env["LAGRANGE_DB_PORT"] || "5432"
    database = env["LAGRANGE_TEST_DB_NAME"] || name
    "ecto://#{user}:#{pass}@#{env["LAGRANGE_TEST_DB_HOST"] || host}:#{port}/#{database}"
  end

  defp url(%{port: port} = server, database) do
    query = if socket = server[:socket], do: "?" <> URI.encode_query(socket: socket), else: ""
    "ecto://postgres:postgres@localhost:#{port}/#{database}#{query}"
  end

  @doc false
  def socket_opts(%URI{query: query}) do
    case query && URI.decode_query(query)["socket"] do
      nil -> []
      socket -> [socket: socket]
    end
  end

  @doc false
  def socket_dir(name) do
    if match?({:unix, :linux}, :os.type()) do
      runtime = System.get_env("XDG_RUNTIME_DIR") || System.tmp_dir!()
      Path.join([runtime, "lagrange-test-pg", name])
    end
  end

  defp read_or_empty(path) do
    case File.read(path) do
      {:ok, contents} -> contents
      {:error, _} -> ""
    end
  end

  defp sha256(data), do: :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)

  @doc false
  def clone_with_retry(server, template, build, name, restart, roles \\ nil) do
    {server, clone(server, template, build, name, roles)}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      if is_nil(restart), do: reraise(error, __STACKTRACE__)
      stop_conn(server)
      clone_again(Exception.message(error), template, build, name, restart, roles)
  catch
    :exit, reason ->
      if is_nil(restart), do: exit(reason)
      stop_conn(server)
      clone_again(Exception.format_exit(reason), template, build, name, restart, roles)
  end

  defp clone_again(failure, template, build, name, restart, roles) do
    Mix.shell().info("==> the test server failed (#{failure}); starting it again")
    server = restart.()
    {server, clone(server, template, build, name, roles)}
  end

  defp clone(server, template, build, name, roles) do
    suffix = if name in [nil, ""], do: "", else: "_" <> name

    run = @run_prefix <> "#{System.pid()}_#{random_suffix()}"
    full = run <> suffix
    database = binary_part(full, 0, min(63, byte_size(full)))
    query!(server, "SELECT pg_advisory_lock(hashtext($1))", [run])

    if template do
      ensure_template(server, template, build)
      make_room(&query!(server, &1, &2).rows, free_bytes(server), template)

      %{rows: [[owner]]} =
        query!(server, "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname = $1", [
          template
        ])

      query!(
        server,
        ~s(CREATE DATABASE "#{database}" TEMPLATE "#{template}" OWNER "#{owner}" STRATEGY FILE_COPY)
      )
    else
      query!(server, ~s(CREATE DATABASE "#{database}"))
    end

    query!(server, ~s(REVOKE CONNECT ON DATABASE "#{database}" FROM PUBLIC))

    if roles,
      do: query!(server, ~s(GRANT CONNECT ON DATABASE "#{database}" TO "#{roles.app[:username]}"))

    database
  end

  @doc false
  def shared_server(env, name \\ @shared_name, sizes \\ nil) do
    shared_server(env, name, sizes, System.monotonic_time(:millisecond) + 60_000)
  end

  defp shared_server(env, name, sizes, deadline) do
    id = container_id(name)

    case id && server_state(id) do
      :running ->
        with :error <- ready(name) do
          if System.monotonic_time(:millisecond) >= deadline, do: not_accepting!(name)
          if full?(id) and clients(id) == 0, do: replace(id, name), else: pause()
          shared_server(env, name, sizes, deadline)
        end

      {:exited, _} ->
        remove_server(id)
        start_shared(env, name, sizes)

      _ ->
        start_shared(env, name, sizes)
    end
  end

  defp ready(name) do
    case probe(name, &System.cmd/3) do
      {:ok, server} -> server
      _ -> :error
    end
  end

  defp replace(id, name) do
    Mix.shell().info(
      "==> the test server #{name} is full and no run is connected; starting a new one"
    )

    remove_server(id)
  end

  defp start_shared(env, name, sizes) do
    sizes = sizes || sizes(false, docker_memory())
    start_server_container(name, [{@server_label, "1"}], sizes, env)
  end

  defp container_id(name) do
    case docker(["inspect", "--type", "container", "--format", "{{.Id}}", name], &System.cmd/3) do
      {:ok, id} -> String.trim(id)
      :error -> nil
    end
  end

  defp full?(id) do
    query = ["exec", id, "psql", "-U", "postgres", "-tAc", "SELECT 1"]
    {out, status} = System.cmd("docker", query, stderr_to_stdout: true)
    status != 0 and out =~ "No space left on device"
  end

  # Read from the process titles: a full server refuses the query that would count them.
  @clients ~S"grep -lE '^postgres: .*(\[local\]|\([0-9]+\))' /proc/[0-9]*/cmdline 2>/dev/null | wc -l"

  @doc false
  def clients(id) do
    with {:ok, out} <- docker(["exec", id, "sh", "-c", @clients], &System.cmd/3),
         {count, ""} <- Integer.parse(String.trim(out)) do
      count
    else
      _ -> nil
    end
  end

  defp own_server(env) do
    sizes = sizes(true, docker_memory())
    key = "#{sizes.tmpfs}-#{sizes.shm}-" <> binary_part(sha256(image()), 0, 12)
    pool = %{account: setting(env, "USER") || "", key: key, size: pool_size(env)}
    server = Enum.find_value(pooled(pool.account, key), &claim/1) || start_own(pool, sizes, env)
    Map.put(server, :pool, pool)
  end

  defp start_own(pool, sizes, env) do
    name = "#{@shared_name}-#{System.pid()}-#{random_suffix()}"
    labels = [{@server_label, "pool"}, {@pool_label, pool.key}, {@account_label, pool.account}]
    server = start_server_container(name, labels, sizes, env)
    take(server) || own_server(env)
  end

  defp pool_size(env) do
    case Integer.parse(setting(env, "LAGRANGE_TEST_SERVER_POOL") || "") do
      {size, ""} when size >= 0 -> size
      _ -> @pool_size
    end
  end

  defp pooled(account, key \\ nil) do
    filters =
      ["label=#{@server_label}=pool", "label=#{@account_label}=#{account}"] ++
        if(key, do: ["label=#{@pool_label}=#{key}"], else: [])

    case docker(
           ["ps" | Enum.flat_map(filters, &["--filter", &1])] ++ ["--format", "{{.Names}}"],
           &System.cmd/3
         ) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      :error -> []
    end
  end

  defp claim(name) do
    with {:ok, server} <- probe(name, &System.cmd/3) do
      try do
        take(server)
      rescue
        _ -> release(server)
      catch
        :exit, _ -> release(server)
      end
    else
      _ -> nil
    end
  end

  defp take(server) do
    case query!(server, "SELECT pg_try_advisory_lock(hashtext($1))", [@pool_lock]) do
      %{rows: [[true]]} ->
        clear(server)
        server

      _ ->
        release(server)
    end
  end

  defp release(server) do
    stop_conn(server)
    nil
  end

  defp clear(server) do
    %{rows: rows} =
      query!(
        server,
        "SELECT datname FROM pg_database WHERE NOT datistemplate AND datname <> 'postgres'"
      )

    for [name] <- rows, do: query!(server, ~s(DROP DATABASE IF EXISTS "#{name}" WITH \(FORCE\)))
    :ok
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  end

  defp setting(env, key), do: Map.get_lazy(env, key, fn -> System.get_env(key) end)

  defp start_server_container(name, labels, sizes, env, attempts \\ 3) do
    if dir = socket_dir(name), do: File.mkdir_p(dir)

    case docker(server_args(name, labels, free_port(), sizes, env), &System.cmd/3) do
      {:ok, _} ->
        await_server(name)

      :error ->
        cond do
          server_state(name) == :running -> await_server(name)
          attempts > 1 -> start_server_container(name, labels, sizes, env, attempts - 1)
          true -> Mix.raise("`docker run` could not start the test server #{name}")
        end
    end
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    port
  end

  @doc false
  def server_args(name, labels, port, %{tmpfs: tmpfs, shm: shm}, env \\ %{}) do
    label_args = Enum.flat_map(labels, fn {key, value} -> ["--label", "#{key}=#{value}"] end)
    settings = Enum.flat_map(@settings, &["-c", &1])

    mount = if dir = socket_dir(name), do: ["-v", "#{dir}:/var/run/postgresql"], else: []

    ["run", "-d", "--rm", "--name", name] ++
      label_args ++
      mount ++
      [
        "--tmpfs",
        "/var/lib/postgresql:rw,size=#{tmpfs}",
        "--shm-size",
        "#{shm}",
        "-p",
        "127.0.0.1:#{port}:5432",
        "-e",
        "POSTGRES_PASSWORD=postgres",
        "--entrypoint",
        "sh",
        image(),
        "-c",
        idle_watch(idle_minutes(labels, env)) <> "exec docker-entrypoint.sh postgres \"$@\"",
        name
      ] ++ settings
  end

  defp idle_minutes(labels, env) do
    with false <- {@server_label, "pool"} in labels,
         {minutes, ""} when minutes >= 0 <-
           Integer.parse(setting(env, "LAGRANGE_TEST_PG_IDLE_MINUTES") || "") do
      minutes
    else
      _ -> @idle_minutes
    end
  end

  defp idle_watch(0), do: ""

  defp idle_watch(minutes) do
    """
    (idle=0; while sleep 60; do
      n=$(#{@clients})
      if [ "$n" = 0 ]; then idle=$((idle + 1)); else idle=0; fi
      if [ "$idle" -ge #{minutes} ]; then kill -INT 1; fi
    done) &
    """
  end

  @doc false
  def sizes(own?, docker_memory) do
    {share, cap, shm} = if own?, do: {6, div(3 * @gb, 2), "128m"}, else: {2, 8 * @gb, "256m"}
    tmpfs = if docker_memory, do: min(div(docker_memory, share), cap), else: div(cap, 4)
    %{tmpfs: tmpfs, shm: shm}
  end

  defp docker_memory do
    with {:ok, out} <- docker(["info", "--format", "{{.MemTotal}}"], &System.cmd/3),
         {total, ""} when total > 0 <- Integer.parse(String.trim(out)) do
      total
    else
      _ -> nil
    end
  end

  defp await_server(name), do: await_server(name, System.monotonic_time(:millisecond) + 60_000)

  defp await_server(name, deadline) do
    case probe(name, &System.cmd/3) do
      {:ok, server} ->
        server

      _ ->
        if System.monotonic_time(:millisecond) < deadline and server_state(name) == :running do
          pause()
          await_server(name, deadline)
        else
          not_accepting!(name)
        end
    end
  end

  defp pause do
    receive do
    after
      200 -> :ok
    end
  end

  defp not_accepting!(name),
    do: Mix.raise("the test server #{name} did not accept connections within 60 s")

  # ⚠️ The entrypoint's init server listens on no TCP address, so only the
  # final server answers `pg_isready -h 127.0.0.1`.
  defp probe(name, run) do
    with {:ok, _} <- docker(["exec", name, "pg_isready", "-q", "-h", "127.0.0.1"], run),
         {:ok, port} <- published_port(name, run),
         {:ok, conn, socket} <- reach(port, mounted_socket(name, run)) do
      {:ok, %{id: name, port: port, conn: conn, socket: socket}}
    end
  end

  defp reach(port, socket) do
    with false <- is_nil(socket),
         {:ok, conn} <- connect(socket: socket) do
      {:ok, conn, socket}
    else
      _ ->
        with {:ok, conn} <- connect(port), do: {:ok, conn, nil}
    end
  end

  @socket_format ~S({{range .Mounts}}{{if eq .Destination "/var/run/postgresql"}}) <>
                   ~S({{.Source}}{{end}}{{end}})

  defp mounted_socket(name, run) do
    with {:ok, out} <- docker(["inspect", "--format", @socket_format, name], run),
         dir when dir != "" <- String.trim(out),
         file = Path.join(dir, ".s.PGSQL.5432"),
         true <- File.exists?(file) do
      file
    else
      _ -> nil
    end
  end

  defp published_port(name, run) do
    with {:ok, out} <- docker(["port", name, "5432/tcp"], run),
         [first | _] <- String.split(out, "\n", trim: true),
         {port, ""} <- first |> String.split(":") |> List.last() |> Integer.parse() do
      {:ok, port}
    else
      _ -> :error
    end
  end

  @doc false
  def connect(port) when is_integer(port), do: connect(hostname: "localhost", port: port)

  def connect(endpoint) do
    {:ok, _} = Application.ensure_all_started(:postgrex)

    with {:ok, conn} <- start_unlinked(endpoint) do
      case Postgrex.query(conn, "SELECT 1", []) do
        {:ok, _} ->
          {:ok, conn}

        {:error, _} ->
          stop_conn(%{conn: conn})
          :error
      end
    end
  rescue
    _ -> :error
  catch
    :exit, _ -> :error
  end

  defp start_unlinked(endpoint) do
    trapping = Process.flag(:trap_exit, true)

    try do
      with {:ok, conn} <-
             Postgrex.start_link(
               endpoint ++
                 [
                   username: "postgres",
                   password: "postgres",
                   database: "postgres",
                   pool_size: 1,
                   backoff_type: :stop,
                   timeout: :timer.minutes(5)
                 ]
             ) do
        Process.unlink(conn)

        receive do
          {:EXIT, ^conn, _} -> :error
        after
          0 -> {:ok, conn}
        end
      end
    after
      Process.flag(:trap_exit, trapping)
    end
  end

  defp stop_conn(%{conn: conn}) do
    GenServer.stop(conn)
  catch
    :exit, _ -> :ok
  end

  defp ensure_template(server, template, build) do
    query!(server, "SELECT pg_advisory_lock(hashtext($1))", [template])

    try do
      if not database_exists?(server, template), do: build_template(server, template, build)
      query!(server, ~s(COMMENT ON DATABASE "#{template}" IS '#{System.os_time(:second)}'))
    after
      query!(server, "SELECT pg_advisory_unlock(hashtext($1))", [template])
    end
  end

  defp build_template(server, template, build) do
    building = template <> "_building"
    query!(server, "SELECT pg_advisory_lock(hashtext($1))", [@role_lock])

    try do
      query!(server, ~s(DROP DATABASE IF EXISTS "#{building}" WITH \(FORCE\)))
      make_room(&query!(server, &1, &2).rows, free_bytes(server))
      Mix.shell().info("==> building the test template #{template}")
      build!(build, url(server, building))

      query!(
        server,
        "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = $1",
        [building]
      )

      query!(server, ~s(ALTER DATABASE "#{building}" RENAME TO "#{template}"))

      query!(
        server,
        ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE true ALLOW_CONNECTIONS false)
      )
    after
      query!(server, "SELECT pg_advisory_unlock(hashtext($1))", [@role_lock])
    end
  end

  defp build!(build, url) do
    build.(url)
  rescue
    error ->
      text = Exception.format(:error, error, __STACKTRACE__)

      if text =~ @template_red or text =~ @template_lost,
        do: reraise(error, __STACKTRACE__),
        else: raise(build_error(text))
  end

  # testing/FR-12200: an error block that names a lost connection and no refusal of
  # the server is the seat's; `clone_with_retry/6` then builds once more.
  defp build_error(output) do
    block =
      output |> String.split("\n") |> Enum.drop_while(&(not String.starts_with?(&1, "** (")))

    text = block |> Enum.join(" ") |> String.split() |> Enum.join(" ")

    if text =~ "DBConnection.ConnectionError" and not (text =~ "Postgrex.Error"),
      do:
        DBConnection.ConnectionError.exception(
          "#{@template_lost}: #{String.slice(text, 0, 300)}; the seat is red, not the tree: " <>
            "run the gate again"
        ),
      else: RuntimeError.exception(template_red(output))
  end

  @doc """
  The error of a template build whose output is `output` (`coding-loop/FR-10242`): the
  migration it names and its first error line, as a red of the tree, never of the seat.
  """
  @spec template_red(String.t()) :: String.t()
  def template_red(output) do
    at = with [file | _] <- Regex.run(@migration, output), do: " at " <> file
    lines = output |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    error = Enum.find(lines, List.last(lines), &String.starts_with?(&1, "** ("))

    "#{@template_red}#{at}: #{error}; the tree is red, not the seat: fix the migration"
  end

  defp database_exists?(server, name) do
    match?(%{rows: [_]}, query!(server, "SELECT 1 FROM pg_database WHERE datname = $1", [name]))
  end

  defp drop_run_database(server, database) do
    for name <- derived_databases(server, database) do
      Postgrex.query(server.conn, ~s(DROP DATABASE IF EXISTS "#{name}" WITH \(FORCE\)), [])
    end

    :ok
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  end

  defp derived_databases(server, database) do
    %{rows: rows} =
      query!(
        server,
        "SELECT datname FROM pg_database WHERE datname = $1 OR starts_with(datname, $1 || '_')",
        [database]
      )

    List.flatten(rows)
  end

  defp query!(server, sql, params \\ []),
    do: Postgrex.query!(server.conn, sql, params, timeout: :infinity)

  defp random_suffix, do: Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)

  @doc """
  Removes the test servers whose owning run is gone and drops, on the shared
  server, dead runs' databases and the templates `stale_templates/3` names,
  keeping those `live.()` returns. An old pin's servers, databases and templates
  go the same way under its `axonn` names, and a container under its worktree
  label once it has exited. Never raises.
  """
  @spec reap((-> MapSet.t())) :: :ok
  def reap(live), do: reap(live, &System.cmd/3)

  @doc false
  def reap(live, run) do
    reap_servers(run)
    with {:ok, server} <- probe(@shared_name, run), do: sweep(server, live)
    :ok
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  end

  defp sweep(:error, _live), do: :ok

  defp sweep(server, live) do
    reap_databases(server, live)
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  after
    stop_conn(server)
  end

  @doc false
  def reap_servers(run \\ &System.cmd/3) do
    for {server, owner} <- [{@server_label, @owner_label}, {@old_server_label, @old_owner_label}],
        {id, owner} <- servers("#{server}=own", owner, run),
        owner_gone?(owner),
        do: remove_server(id, run)

    for {id, _worktree} <- servers(@old_worktree_label, @old_worktree_label, run),
        match?({:exited, _}, server_state(id, run)),
        do: remove_server(id, run)

    :ok
  end

  defp owner_gone?(owner) do
    case Integer.parse(owner) do
      {pid, ""} -> not os_pid_alive?(pid)
      _ -> false
    end
  end

  defp servers(filter, label, run) do
    format = "{{.ID}}\t{{.Label \"#{label}\"}}"

    case docker(["ps", "-a", "--filter", "label=#{filter}", "--format", format], run) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [id, value] <- [String.split(line, "\t")],
            do: {id, value}

      :error ->
        []
    end
  end

  defp reap_databases(server, live) do
    %{rows: rows} =
      query!(
        server,
        "SELECT datname, datistemplate, shobj_description(oid, 'pg_database') FROM pg_database"
      )

    names = for [name, _, _] <- rows, do: name

    sql = &query!(server, &1, &2).rows
    drop_dead_runs(names, &os_pid_alive?/1, sql)
    drop_stale_templates(rows, live, System.os_time(:second), sql)
  end

  @doc false
  def drop_stale_templates(rows, live, now, sql) do
    templates = templates(rows)
    stale = stale_templates(templates, live, now)
    for {name, used} <- templates, name in stale, do: drop_template(sql, name, used)
    :ok
  end

  @doc false
  def templates(rows) do
    for [name, template?, used] <- rows,
        template? or String.ends_with?(name, "_building"),
        String.starts_with?(name, [@template_prefix, @old_template_prefix]),
        do: {name, used}
  end

  @doc """
  The run databases among `names` whose run is gone: `lagrange_test_<pid>_<suffix>`
  or the old pin's `axonn_test_<pid>_<suffix>`, and anything derived from
  it, where `alive?.(pid)` is false.
  """
  def dead_run_databases(names, alive?) do
    for name <- names,
        [_, pid] <- [
          Regex.run(~r/\A(?:#{@run_prefix}|#{@old_run_prefix})(\d+)_[0-9a-f]+(?:_.*)?\z/, name)
        ],
        not alive?.(String.to_integer(pid)),
        do: name
  end

  @doc false
  def drop_dead_runs(names, alive?, sql) do
    for name <- dead_run_databases(names, alive?), drop_unheld(sql, name), do: name
  end

  defp drop_unheld(sql, name) do
    [key] = Regex.run(~r/\A(?:#{@run_prefix}|#{@old_run_prefix})\d+_[0-9a-f]+/, name)

    if sql.("SELECT pg_try_advisory_lock(hashtext($1))", [key]) == [[true]] do
      try do
        if sql.("SELECT 1 FROM pg_stat_activity WHERE datname = $1", [name]) == [] do
          sql.(~s(DROP DATABASE IF EXISTS "#{name}" WITH \(FORCE\)), [])
          true
        end
      after
        sql.("SELECT pg_advisory_unlock(hashtext($1))", [key])
      end
    end
  end

  @doc """
  The templates to drop: unused for over three hours by their `COMMENT`, a Unix
  time, neither one of the three last used nor among `live.()`. One without a
  time is of a build that is running, whose lock keeps it, or was killed. `live`
  is called only when some template is old enough.
  """
  def stale_templates(templates, live, now) do
    kept =
      templates
      |> Enum.filter(fn {_name, used} -> used_at(used) > 0 end)
      |> Enum.sort_by(fn {_name, used} -> used_at(used) end, :desc)
      |> Enum.take(@templates_kept)

    case for {name, used} = template <- templates,
             now - used_at(used) > @template_idle_seconds,
             template not in kept,
             do: name do
      [] ->
        []

      old ->
        live = live.()
        Enum.reject(old, &MapSet.member?(live, &1))
    end
  end

  defp drop_template(sql, template, used) do
    lock = String.replace_suffix(template, "_building", "")

    if sql.("SELECT pg_try_advisory_lock(hashtext($1))", [lock]) == [[true]] do
      try do
        if sql.(
             "SELECT shobj_description(oid, 'pg_database') FROM pg_database WHERE datname = $1",
             [template]
           ) == [[used]] do
          sql.(~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false), [])
          sql.(~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)), [])
        end
      after
        sql.("SELECT pg_advisory_unlock(hashtext($1))", [lock])
      end
    end
  end

  @doc false
  def make_room(sql, free, keep \\ nil) do
    sized =
      for [name, size, used] <-
            sql.(
              "SELECT datname, pg_database_size(datname), shobj_description(oid, 'pg_database') " <>
                "FROM pg_database WHERE datistemplate",
              []
            ),
          String.starts_with?(name, [@template_prefix, @old_template_prefix]),
          do: {name, size, used}

    drop = evict(sized, free) -- [keep]
    for {name, _size, used} <- sized, name in drop, do: drop_template(sql, name, used)
    :ok
  end

  @doc """
  The templates to drop, least recently used first, until `free` bytes of the server's
  tmpfs hold twice the largest template: a new one, or a clone, and the clone's writes. `free` of
  `nil` drops none.
  """
  def evict(_templates, nil), do: []

  def evict(templates, free) do
    need = 2 * Enum.max(Enum.map(templates, &elem(&1, 1)), fn -> 0 end)

    templates
    |> Enum.sort_by(fn {_name, _size, used} -> used_at(used) end)
    |> Enum.reduce_while({free, []}, fn {name, size, _used}, {free, drop} ->
      if free >= need, do: {:halt, {free, drop}}, else: {:cont, {free + size, [name | drop]}}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp used_at(used) do
    case Integer.parse(used || "") do
      {at, ""} -> at
      _ -> 0
    end
  end

  defp free_bytes(%{id: nil}), do: nil

  defp free_bytes(server) do
    with {:ok, out} <-
           docker(["exec", server.id, "df", "-Pk", "/var/lib/postgresql"], &System.cmd/3),
         [_, line | _] <- String.split(out, "\n", trim: true),
         [_, _, _, kb | _] <- String.split(line),
         {kb, ""} <- Integer.parse(kb) do
      kb * 1024
    else
      _ -> nil
    end
  end

  @doc false
  def os_pid_alive?(pid) do
    match?({_, 0}, System.cmd("kill", ["-0", to_string(pid)], stderr_to_stdout: true))
  end

  @doc """
  `:running`, `{:exited, finished_at}` in Unix seconds, or `:unknown` when
  Docker cannot say or the container does not exist.
  """
  def server_state(id) do
    server_state(id, &System.cmd/3)
  end

  defp server_state(id, run) do
    case docker(["inspect", "--format", "{{.State.Running}}\t{{.State.FinishedAt}}", id], run) do
      {:ok, out} -> parse_state(String.trim(out))
      :error -> :unknown
    end
  end

  defp parse_state("true\t" <> _), do: :running

  defp parse_state("false\t" <> finished) do
    case DateTime.from_iso8601(finished) do
      {:ok, at, _offset} -> {:exited, DateTime.to_unix(at)}
      _ -> :unknown
    end
  end

  defp parse_state(_), do: :unknown

  @doc "Removes a test server and any anonymous volume it mounted."
  def remove_server(id) do
    remove_server(id, &System.cmd/3)
  end

  defp remove_server(id, run) do
    volumes = anonymous_volumes(id, run)
    docker(["rm", "-f", "-v", id], run)
    if volumes != [], do: docker(["volume", "rm" | volumes], run)
    :ok
  end

  @mounts_format "{{range .Mounts}}{{if eq .Type \"volume\"}}{{.Name}}\n{{end}}{{end}}"
  @anonymous_filter "label=com.docker.volume.anonymous"

  @doc false
  def anonymous_volumes(container_id, run) do
    with {:ok, mounted} <- docker(["inspect", "--format", @mounts_format, container_id], run),
         {:ok, anonymous} <- docker(["volume", "ls", "-q", "--filter", @anonymous_filter], run) do
      anonymous = MapSet.new(String.split(anonymous, "\n", trim: true))

      mounted
      |> String.split("\n", trim: true)
      |> Enum.filter(&MapSet.member?(anonymous, &1))
    else
      :error -> []
    end
  end

  # ⚠️ Never raises: it runs in the `after` that holds the suite's exit status.
  defp docker(args, run) do
    case run.("docker", args, stderr_to_stdout: true) do
      {output, 0} -> {:ok, output}
      {_output, _status} -> :error
    end
  rescue
    _ -> :error
  end

  # `nil` where Docker answers, else the installed binaries' directory.
  defp native_bin! do
    case docker_info() do
      :ok ->
        pull_image()
        nil

      {:error, reason} ->
        NativeServer.bin(image()) || Mix.raise(unavailable() <> reason)
    end
  end

  defp docker_info do
    with docker when is_binary(docker) <- System.find_executable("docker"),
         {out, status} when status != 0 <-
           System.cmd(docker, ["info", "--format", "{{.ServerVersion}}"], stderr_to_stdout: true) do
      {:error, "\n\nthe docker daemon is not responding (#{status}):\n\n#{out}"}
    else
      nil -> {:error, ""}
      {_, 0} -> :ok
    end
  end

  defp pull_image do
    case System.cmd("docker", ["image", "inspect", image()], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {_, _} ->
        Mix.shell().info("==> pulling #{image()}, which is not in the local image store")

        case System.cmd("docker", ["pull", image()], into: IO.binstream(:stdio, :line)) do
          {_, 0} -> :ok
          {_, status} -> Mix.raise("`docker pull #{image()}` failed with status #{status}.")
        end
    end
  end
end
