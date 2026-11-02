defmodule LagrangeTestKit.Database do
  @moduledoc """
  A suite's database (`testing/FR-019`, `testing/FR-020`, `testing/FR-063`, `testing/FR-906`).

  With no server named, one tuned PostgreSQL per machine runs as the
  `lagrange-test-pg` container: data on tmpfs, durability off, and it stops
  itself after 30 minutes with no client. A template, named by
  `template_name/1` over the files that define it, is built once under an
  advisory lock; each run clones it with `STRATEGY FILE_COPY` and drops the
  clone at the end. Every run first drops the databases of runs whose OS
  process is gone and templates unused for three days.
  `LAGRANGE_TEST_FRESH_SERVER=1` gives a run a server of its own, at a sixth
  of the Docker VM up to 1.5 GB of tmpfs and 128 MB of shared memory, where
  the shared one takes half up to 8 GB and 256 MB (`testing/FR-906`). A
  `LAGRANGE_TEST_*` variable is read before its `AXONN_TEST_*` name, and
  role setup holds both role locks (`testing/FR-292`).
  """

  @shared_name "lagrange-test-pg"
  @server_label "lagrange.test.server"
  @old_server_label "axonn.test.server"
  @owner_label "lagrange.test.owner"
  @old_owner_label "axonn.test.owner"
  @legacy_label "axonn.worktree"
  @run_prefix "lagrange_test_"
  @run_prefixes ["lagrange_test_", "axonn_test_"]
  @template_prefix "lagrange_tpl_"
  @role_locks ["axonn_test_roles", "lagrange_test_roles"]
  @template_idle_seconds 3 * 24 * 3600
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

  import LagrangeTestKit.Env, only: [renamed: 2, both: 2]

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

  @doc "The line a run stops with when there is no server and no Docker."
  @spec unavailable() :: String.t()
  def unavailable do
    "no test database: install Docker so the test kit can start one, " <>
      "or set DATABASE_URL (or LAGRANGE_DB_HOST) to a PostgreSQL server you run"
  end

  @doc """
  The server image a run starts: `LAGRANGE_POSTGRES_IMAGE` or
  `AXONN_POSTGRES_IMAGE` in `env`, else the same keys of the service pin
  (`LagrangeTestKit.ServicePin.read/1`). Raises naming both when neither exists.
  """
  @spec image(map(), Path.t(), Path.t() | nil) :: String.t()
  def image(
        env \\ System.get_env(),
        dir \\ File.cwd!(),
        framework \\ LagrangeTestKit.ServicePin.framework()
      ) do
    case renamed(env, "POSTGRES_IMAGE") ||
           renamed(LagrangeTestKit.ServicePin.read(dir, framework), "POSTGRES_IMAGE") do
      image when is_binary(image) ->
        image

      nil ->
        raise "no test database image: set LAGRANGE_POSTGRES_IMAGE, or add " <>
                "LAGRANGE_POSTGRES_IMAGE (or AXONN_POSTGRES_IMAGE) to a services.env " <>
                "at or above #{Path.expand(dir)}"
    end
  end

  @doc """
  `{:named, url}` when `env` names a server, otherwise `{:run, run}`: a
  database cloned for this run on the shared server, or on one of its own
  with `own: true` or `LAGRANGE_TEST_FRESH_SERVER=1`. Options: `template:`, the
  files whose contents name the template; `build:`, a function given the
  template's URL that creates and fills it; `live:`, a function returning
  the templates not to drop however old.
  """
  @spec open(map(), String.t(), keyword()) :: {:named, String.t()} | {:run, run()}
  def open(env, name, opts \\ []) do
    cond do
      url = env["DATABASE_URL"] ->
        {:named, url}

      host = renamed(env, "DB_HOST") ->
        {:named, named_url(env, host, name)}

      true ->
        ensure_docker!()
        template = if opts[:build], do: template_name(Keyword.get(opts, :template, []))
        reap(Keyword.get(opts, :live, fn -> MapSet.new([template]) end))
        own? = Keyword.get(opts, :own, renamed(env, "TEST_FRESH_SERVER") == "1")
        server = if own?, do: own_server(), else: shared_server()
        {server, database} = clone_with_retry(server, template, opts[:build], name, own?)
        {:run, %{url: url(server.port, database), database: database, server: server}}
    end
  end

  @doc "Drops a run's database, and removes its server when it had one of its own."
  @spec close(run()) :: :ok
  def close(%{server: server, database: database}) do
    drop_run_database(server, database)
    stop_conn(server)
    if server[:own], do: remove_server(server.id)
    :ok
  end

  @doc """
  A `build:` that runs `mix args` in `dir` with the template's server and
  name in `LAGRANGE_DB_*` and `LAGRANGE_TEST_DB_*`, and in their `AXONN_` names,
  plus `env`.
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
          both("DB_HOST", "localhost") ++
          both("DB_PORT", port) ++
          both("DB_SUPERUSER", "postgres") ++
          both("DB_SUPERPASS", "postgres") ++
          both("TEST_DB_HOST", "localhost") ++
          both("TEST_DB_PORT", port) ++ both("TEST_DB_NAME", database) ++ env

      {_, status} = System.cmd("mix", args, cd: dir, env: env, into: IO.binstream(:stdio, :line))
      if status != 0, do: Mix.raise("building the test template failed (#{status})")
      :ok
    end
  end

  @doc """
  The template a set of files names: `lagrange_tpl_` and the first 16 hex of
  sha256 over the server image and each file's name and contents, sorted.
  A missing file counts as empty.
  """
  @spec template_name([Path.t()]) :: String.t()
  def template_name(files) do
    digest =
      files
      |> Enum.map(&{Path.basename(&1), read_or_empty(&1)})
      |> Enum.sort()
      |> Enum.map(fn {name, contents} -> [name, 0, contents, 0] end)
      |> then(&sha256([image(), 0 | &1]))

    @template_prefix <> binary_part(digest, 0, 16)
  end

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
  `tenant_id`, then its `tenants` row and the rows recorded with
  `committed/3`, retrying a delete a
  foreign key holds until the rows referring to it are gone.
  """
  def delete_tenant!(repo, tenant_id) do
    recorded =
      case GenServer.whereis({:global, {__MODULE__, tenant_id}}) do
        nil -> []
        holder -> Agent.get(holder, & &1) |> tap(fn _ -> Agent.stop(holder) end)
      end

    fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo, sandbox: false)

      tenant_rows =
        for [table, column] <-
              Ecto.Adapters.SQL.query!(repo, @tenant_tables, [@tenant_columns]).rows,
            do: {~s|DELETE FROM "#{table}" WHERE "#{column}"::text = $1|, [tenant_id]}

      keyed =
        for {table, id} <- [{"tenants", tenant_id} | recorded],
            do: {~s|DELETE FROM "#{table}" WHERE id::text = $1|, [id]}

      delete_in_order!(repo, tenant_rows ++ keyed)
    end
    |> Task.async()
    |> Task.await(:infinity)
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

  defp deleted?(repo, {sql, params}) do
    case Ecto.Adapters.SQL.query(repo, sql, params) do
      {:ok, _} -> true
      {:error, %Postgrex.Error{postgres: %{code: :foreign_key_violation}}} -> false
      {:error, %Postgrex.Error{postgres: %{code: :undefined_table}}} -> true
      {:error, error} -> raise error
    end
  end

  defp named_url(env, host, name) do
    user = renamed(env, "DB_SUPERUSER") || "postgres"
    pass = renamed(env, "DB_SUPERPASS") || "postgres"
    port = renamed(env, "TEST_DB_PORT") || renamed(env, "DB_PORT") || "5432"
    database = renamed(env, "TEST_DB_NAME") || name
    "ecto://#{user}:#{pass}@#{renamed(env, "TEST_DB_HOST") || host}:#{port}/#{database}"
  end

  defp url(port, database), do: "ecto://postgres:postgres@localhost:#{port}/#{database}"

  defp read_or_empty(path) do
    case File.read(path) do
      {:ok, contents} -> contents
      {:error, _} -> ""
    end
  end

  defp sha256(data), do: :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)

  defp clone_with_retry(server, template, build, name, own?) do
    {server, clone(server, template, build, name)}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      if own? do
        reraise error, __STACKTRACE__
      else
        Mix.shell().info(
          "==> the test server failed (#{Exception.message(error)}); starting it again"
        )

        server = shared_server()
        {server, clone(server, template, build, name)}
      end
  end

  defp clone(server, template, build, name) do
    suffix = if name in [nil, ""], do: "", else: "_" <> name

    full = @run_prefix <> "#{System.pid()}_#{random_suffix()}" <> suffix
    database = binary_part(full, 0, min(63, byte_size(full)))

    if template do
      ensure_template(server, template, build)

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
    database
  end

  defp shared_server do
    case server_state(@shared_name) do
      :running ->
        await_server(@shared_name)

      {:exited, _} ->
        docker(["rm", "-f", "-v", @shared_name], &System.cmd/3)
        start_server_container(@shared_name, [{@server_label, "1"}])

      :unknown ->
        start_server_container(@shared_name, [{@server_label, "1"}])
    end
  end

  defp own_server do
    name = "#{@shared_name}-#{System.pid()}-#{random_suffix()}"

    name
    |> start_server_container([{@server_label, "own"}, {@owner_label, System.pid()}])
    |> Map.put(:own, true)
  end

  defp start_server_container(name, labels, attempts \\ 3) do
    case docker(server_args(name, labels, free_port()), &System.cmd/3) do
      {:ok, _} ->
        await_server(name)

      :error ->
        cond do
          server_state(name) == :running -> await_server(name)
          attempts > 1 -> start_server_container(name, labels, attempts - 1)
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

  defp server_args(name, labels, port) do
    own? = Enum.any?(labels, &(&1 == {@server_label, "own"}))
    server_args(name, labels, port, sizes(own?, docker_memory()))
  end

  @doc false
  def server_args(name, labels, port, %{tmpfs: tmpfs, shm: shm}) do
    label_args = Enum.flat_map(labels, fn {key, value} -> ["--label", "#{key}=#{value}"] end)
    settings = Enum.flat_map(@settings, &["-c", &1])

    ["run", "-d", "--rm", "--name", name] ++
      label_args ++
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
        idle_watch() <> "exec docker-entrypoint.sh postgres \"$@\"",
        name
      ] ++ settings
  end

  defp idle_watch do
    """
    (idle=0; while sleep 60; do
      n=$(psql -U postgres -tAc "SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'client backend' AND pid <> pg_backend_pid()" 2>/dev/null) || continue
      if [ "$n" = 0 ]; then idle=$((idle + 1)); else idle=0; fi
      if [ "$idle" -ge #{@idle_minutes} ]; then kill -INT 1; fi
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
    with {:ok, _} <- docker(["exec", name, "pg_isready", "-q", "-h", "127.0.0.1"], &System.cmd/3),
         {:ok, port} <- published_port(name),
         {:ok, conn} <- connect(port) do
      %{id: name, port: port, conn: conn}
    else
      _ ->
        if System.monotonic_time(:millisecond) < deadline and server_state(name) == :running do
          receive do
          after
            200 -> :ok
          end

          await_server(name, deadline)
        else
          Mix.raise("the test server #{name} did not accept connections within 60 s")
        end
    end
  end

  defp published_port(name) do
    with {:ok, out} <- docker(["port", name, "5432/tcp"], &System.cmd/3),
         [first | _] <- String.split(out, "\n", trim: true),
         {port, ""} <- first |> String.split(":") |> List.last() |> Integer.parse() do
      {:ok, port}
    else
      _ -> :error
    end
  end

  defp connect(port) do
    {:ok, _} = Application.ensure_all_started(:postgrex)
    trapping = Process.flag(:trap_exit, true)

    try do
      Postgrex.start_link(
        hostname: "localhost",
        port: port,
        username: "postgres",
        password: "postgres",
        database: "postgres",
        pool_size: 1,
        sync_connect: true,
        backoff_type: :stop,
        timeout: :timer.minutes(5)
      )
    after
      Process.flag(:trap_exit, trapping)
    end
  rescue
    _ -> :error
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
    for lock <- @role_locks, do: query!(server, "SELECT pg_advisory_lock(hashtext($1))", [lock])

    try do
      query!(server, ~s(DROP DATABASE IF EXISTS "#{building}" WITH \(FORCE\)))
      Mix.shell().info("==> building the test template #{template}")
      build.(url(server.port, building))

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
      for lock <- Enum.reverse(@role_locks),
          do: query!(server, "SELECT pg_advisory_unlock(hashtext($1))", [lock])
    end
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
  keeping those `live.()` returns. Never raises.
  """
  @spec reap((-> MapSet.t())) :: :ok
  def reap(live) do
    reap_servers()

    with :running <- server_state(@shared_name),
         {:ok, port} <- published_port(@shared_name),
         {:ok, conn} <- connect(port) do
      server = %{id: @shared_name, port: port, conn: conn}

      try do
        reap_databases(server, live)
      after
        GenServer.stop(conn)
      end
    end

    :ok
  rescue
    _ -> :ok
  catch
    :exit, _ -> :ok
  end

  defp reap_servers do
    for {server, owner} <- [{@server_label, @owner_label}, {@old_server_label, @old_owner_label}],
        {id, owner} <- servers("#{server}=own", owner),
        owner_gone?(owner),
        do: remove_server(id)

    for {id, _} <- servers(@legacy_label, @legacy_label),
        match?({:exited, _}, server_state(id)),
        do: remove_server(id)
  end

  defp owner_gone?(owner) do
    case Integer.parse(owner) do
      {pid, ""} -> not os_pid_alive?(pid)
      _ -> false
    end
  end

  defp servers(filter, label) do
    format = "{{.ID}}\t{{.Label \"#{label}\"}}"

    case docker(["ps", "-a", "--filter", "label=#{filter}", "--format", format], &System.cmd/3) do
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

    for name <- dead_run_databases(names, &os_pid_alive?/1) do
      query!(server, ~s(DROP DATABASE IF EXISTS "#{name}" WITH \(FORCE\)))
    end

    templates =
      for [name, true, used] <- rows,
          String.starts_with?(name, [@template_prefix, "axonn_tpl_"]),
          do: {name, used}

    case stale_templates(templates, live, System.os_time(:second)) do
      [] -> :ok
      stale -> Enum.each(stale, &drop_template(server, &1))
    end
  end

  @doc """
  The run databases among `names` whose run is gone: `lagrange_test_<pid>_<suffix>`
  or the old pin's `axonn_test_<pid>_<suffix>`, and anything derived from
  it, where `alive?.(pid)` is false.
  """
  def dead_run_databases(names, alive?) do
    for name <- names,
        [_, pid] <- [
          Regex.run(~r/\A(?:#{Enum.join(@run_prefixes, "|")})(\d+)_[0-9a-f]+(?:_.*)?\z/, name)
        ],
        not alive?.(String.to_integer(pid)),
        do: name
  end

  @doc """
  The templates to drop: unused for over three days by their `COMMENT`, a Unix
  time, and not among `live.()`. `live` is called only when some template is
  old enough.
  """
  def stale_templates(templates, live, now) do
    case for {name, used} <- templates, old?(used, now), do: name do
      [] ->
        []

      old ->
        live = live.()
        Enum.reject(old, &MapSet.member?(live, &1))
    end
  end

  defp old?(used, now) do
    case Integer.parse(used || "") do
      {at, ""} -> now - at > @template_idle_seconds
      _ -> true
    end
  end

  defp drop_template(server, template) do
    if match?(
         %{rows: [[true]]},
         query!(server, "SELECT pg_try_advisory_lock(hashtext($1))", [template])
       ) do
      try do
        query!(server, ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false))
        query!(server, ~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)))
      after
        query!(server, "SELECT pg_advisory_unlock(hashtext($1))", [template])
      end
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
    case docker(
           ["inspect", "--format", "{{.State.Running}}\t{{.State.FinishedAt}}", id],
           &System.cmd/3
         ) do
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
    volumes = anonymous_volumes(id, &System.cmd/3)
    docker(["rm", "-f", "-v", id], &System.cmd/3)
    if volumes != [], do: docker(["volume", "rm" | volumes], &System.cmd/3)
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

  # Never raises: it runs in the `after` that holds the suite's exit status.
  defp docker(args, run) do
    case run.("docker", args, stderr_to_stdout: true) do
      {output, 0} -> {:ok, output}
      {_output, _status} -> :error
    end
  rescue
    _ -> :error
  end

  defp ensure_docker! do
    if is_nil(System.find_executable("docker")), do: Mix.raise(unavailable())

    case System.cmd("docker", ["info", "--format", "{{.ServerVersion}}"], stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, status} -> Mix.raise("the docker daemon is not responding (#{status}):\n\n#{out}")
    end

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
