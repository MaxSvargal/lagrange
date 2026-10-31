defmodule Lagrange.Hosting.DataStore.Dump do
  @moduledoc """
  The logical capture of one tenant store, and the restore from one.

  Reached through `Lagrange.Hosting.DataStore.capture/2` and `restore/3`. It knows
  nothing about rows, environments or retention -- that is
  `Lagrange.Hosting.StoreSnapshot`, which gates a restore. This module only moves
  bytes between a database and a file, and says truthfully whether it finished.

  ## As the store's own role, not the provisioner

  Both halves connect with the sandbox's credential. That role owns every
  object its migrations made and holds `CONNECT` on its own database and no
  other, so the capture reads exactly one tenant's data and cannot read a
  neighbour's even if a name were wrong.

  ## Capture: `pg_dump -Fc`, into `<path>.partial`, renamed on exit 0

  `pg_dump` runs in one `REPEATABLE READ` transaction and takes `ACCESS SHARE`
  locks only, so the store keeps serving reads and writes while it runs. The
  file is written under a `.partial` name and renamed only after `pg_dump`
  exits 0 and the bytes are synced -- but the ROW, not the file name, is what
  a restore trusts, because a rename is not a record anyone reads.

  `--no-owner --no-acl`: ownership and grants are the platform's, made by
  `DataStore.create/2` on the database, not the tenant's to carry in a dump.
  `--lock-wait-timeout`: a migration already holding an `ACCESS EXCLUSIVE`
  lock would otherwise park the capture -- and the publish behind it --
  indefinitely.

  ## Restore: one transaction, or nothing

  `pg_restore --clean` drops only what the dump contains, so a table a bad
  migration created would survive and the store would hold the capture plus
  the migration's leftovers. So the restore instead wipes every object the
  role owns in `public` and then replays the dump, both in ONE
  `psql --single-transaction`: a restore that fails half-way rolls back to the
  store as it was, never to an empty one.

  Extensions and their comments are left out of the replay: the platform
  creates them in every store (`sandbox/FR-247`) and owns them, so the store's
  role could not comment on or create them.

  ## Which `pg_dump`

  See `Lagrange.Hosting.DataStore.PgTools`. `pg_dump` refuses a server newer than
  itself, and the one on a developer's `PATH` is routinely older than the
  server -- for example `pg_dump` 14 on `PATH` against a PostgreSQL 17 test
  container.
  """

  alias Lagrange.Hosting.DataStore.PgTools

  @lock_wait "30s"

  @typedoc "Where the store is and who may read it."
  @type store :: %{role: String.t(), secret: String.t(), database: String.t()}

  @doc """
  Dumps `store` to `path`. Returns the size and SHA-256 of the finished file.

  Nothing is left at `path` unless this returns `{:ok, _}`.
  """
  @spec capture(store(), String.t()) ::
          {:ok, %{size_bytes: non_neg_integer(), sha256: String.t(), tools: String.t()}}
          | {:error, term()}
  def capture(store, path) do
    partial = path <> ".partial"

    with {:ok, tools} <- tools_for(store),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- chmod_dir(Path.dirname(path)),
         :ok <-
           run(tools.pg_dump, store, [
             "--format=custom",
             "--no-owner",
             "--no-acl",
             "--lock-wait-timeout=#{@lock_wait}",
             "--file=#{partial}"
           ]),
         :ok <- sync(partial),
         :ok <- File.chmod(partial, 0o600),
         :ok <- File.rename(partial, path),
         {:ok, %File.Stat{size: size}} <- File.stat(path) do
      {:ok, %{size_bytes: size, sha256: sha256(path), tools: tools.version}}
    else
      {:error, reason} ->
        _ = File.rm(partial)
        {:error, reason}
    end
  end

  @doc """
  Replaces the contents of `store` with the dump at `path`, atomically.

  `expected` is what the ledger recorded at capture -- the file is checked
  against it first, so a dump truncated or overwritten after its capture
  completed is refused like an unfinished one.
  """
  @spec restore(store(), String.t(), %{size_bytes: integer(), sha256: String.t()}) ::
          :ok | {:error, term()}
  def restore(store, path, expected) do
    script = path <> ".restore.sql"
    list = path <> ".restore.list"

    with :ok <- matches(path, expected),
         {:ok, tools} <- tools_for(store),
         :ok <- tenant_entries(tools, path, list),
         {_, 0} <-
           System.cmd(
             tools.pg_restore,
             ["--no-owner", "--no-acl", "--use-list=#{list}", "--file=#{script}", path],
             stderr_to_stdout: true
           )
           |> or_error(:pg_restore),
         _ <- File.rm(list),
         :ok <- File.chmod(script, 0o600) do
      wipe = path <> ".wipe.sql"

      try do
        File.write!(wipe, wipe_sql())

        run(tools.psql, store, [
          "--no-psqlrc",
          "--quiet",
          "--set=ON_ERROR_STOP=1",
          "--single-transaction",
          "--file=#{wipe}",
          "--file=#{script}"
        ])
      after
        File.rm(wipe)
        File.rm(script)
      end
    else
      {:error, reason} ->
        _ = File.rm(script)
        _ = File.rm(list)
        {:error, reason}
    end
  end

  # -- internals --------------------------------------------------------------

  @platform_entry ~r/^\d+; \d+ \d+ (EXTENSION|COMMENT - EXTENSION) /

  defp tenant_entries(tools, path, list) do
    case System.cmd(tools.pg_restore, ["--list", path], stderr_to_stdout: true)
         |> or_error(:pg_restore) do
      {output, 0} ->
        entries =
          output
          |> String.split("\n")
          |> Enum.reject(&Regex.match?(@platform_entry, &1))
          |> Enum.join("\n")

        File.write(list, entries)

      error ->
        error
    end
  end

  defp tools_for(store) do
    with {:ok, major} <- server_major(store), do: PgTools.resolve(major)
  end

  defp server_major(store) do
    case Lagrange.Hosting.DataStore.connect_as(store.role, store.secret, store.database) do
      {:ok, conn} ->
        try do
          case Postgrex.query(conn, "SHOW server_version_num", []) do
            {:ok, %{rows: [[num]]}} -> {:ok, div(String.to_integer(num), 10_000)}
            {:error, error} -> {:error, {:unreachable, Exception.message(error)}}
          end
        after
          Lagrange.Hosting.DataStore.close(conn)
        end

      # `connect_as/3` stops a refused handshake rather than retrying it, so
      # the server's own words are already gone by here -- say what was
      # attempted instead, which is what the operator reading the failed row
      # can act on.
      {:error, {:refused, _}} ->
        {:error,
         {:unreachable,
          "the server refused a connection to #{store.database} as #{store.role} " <>
            "(wrong credential, or the role cannot log in)"}}

      {:error, error} ->
        {:error, {:unreachable, describe(error)}}
    end
  end

  # ⚠️ The secret goes in the child's ENVIRONMENT, never its argv: argv is
  # world-readable under `/proc/<pid>/cmdline`, and the environment is 0400.
  defp run(executable, store, args) do
    {host, port} = address()

    connection = [
      "--host=#{host}",
      "--port=#{port}",
      "--username=#{store.role}",
      "--dbname=#{store.database}",
      "--no-password"
    ]

    System.cmd(executable, connection ++ args,
      env: [
        {"PGPASSWORD", store.secret},
        {"PGCONNECT_TIMEOUT", "10"},
        {"PGAPPNAME", "lagrange-snapshot"}
      ],
      stderr_to_stdout: true
    )
    |> or_error(Path.basename(executable))
    |> case do
      {_, 0} -> :ok
      error -> error
    end
  end

  defp or_error({output, 0}, _tool), do: {output, 0}

  defp or_error({output, status}, tool),
    do: {:error, {:tool_failed, "#{tool} exited #{status}: #{String.trim(output)}"}}

  # The address the tools reach the store at. Configurable apart from
  # `:sandbox_database` because on the production host that is pgbouncer in
  # TRANSACTION pooling, and `pg_dump` sets session state before it opens its
  # snapshot transaction -- state a transaction pooler is free to hand to a
  # different backend. the `platform` role points this at the tenant
  # cluster itself.
  defp address do
    sandbox = Lagrange.Config.fetch_env!(:lagrange_hosting, :sandbox_database)
    own = Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.DataStore, [])

    host =
      own[:dump_host] || Keyword.get(sandbox, :hostname) || Keyword.fetch!(sandbox, :socket_dir)

    {host, own[:dump_port] || Keyword.fetch!(sandbox, :port)}
  end

  defp matches(path, expected) do
    case File.stat(path) do
      {:ok, %File.Stat{size: size}} when size != expected.size_bytes ->
        {:error,
         {:dump_altered, "#{path} is #{size} bytes; its capture recorded #{expected.size_bytes}"}}

      {:ok, _} ->
        if sha256(path) == expected.sha256,
          do: :ok,
          else: {:error, {:dump_altered, "#{path} no longer matches its recorded SHA-256"}}

      {:error, reason} ->
        {:error, {:dump_missing, "#{path}: #{:file.format_error(reason)}"}}
    end
  end

  defp sha256(path) do
    path
    |> File.stream!(65_536)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  # The bytes, not only the rename, have to survive a crash: a row that says
  # `completed` over a file the kernel never wrote is a lie.
  defp sync(path) do
    with {:ok, io} <- :file.open(String.to_charlist(path), [:read, :raw, :binary]) do
      try do
        :file.sync(io)
      after
        :file.close(io)
      end
    end
  end

  defp chmod_dir(dir), do: File.chmod(dir, 0o700)

  # Everything the role owns in `public`, dropped by name. Names are collected
  # as TEXT when the loop opens, so an object a previous CASCADE already took is
  # skipped by `IF EXISTS` rather than rendered as a bare oid. Objects that
  # belong to an extension are left alone: the role could not drop them, and
  # the dump does not recreate them.
  defp wipe_sql do
    """
    DO $wipe$
    DECLARE r record;
    BEGIN
      FOR r IN
        SELECT CASE c.relkind WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW'
                              WHEN 'f' THEN 'FOREIGN TABLE' WHEN 'S' THEN 'SEQUENCE'
                              ELSE 'TABLE' END AS kind,
               format('%I.%I', n.nspname, c.relname) AS name
        FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relowner = current_user::regrole
          AND c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
                            AND d.deptype IN ('e', 'a', 'i'))
        ORDER BY c.relkind = 'S'
      LOOP
        EXECUTE format('DROP %s IF EXISTS %s CASCADE', r.kind, r.name);
      END LOOP;

      FOR r IN
        SELECT p.oid::regprocedure::text AS name
        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proowner = current_user::regrole
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid
                            AND d.deptype = 'e')
      LOOP
        EXECUTE format('DROP ROUTINE IF EXISTS %s CASCADE', r.name);
      END LOOP;

      FOR r IN
        SELECT CASE t.typtype WHEN 'd' THEN 'DOMAIN' ELSE 'TYPE' END AS kind,
               format('%I.%I', n.nspname, t.typname) AS name
        FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE n.nspname = 'public' AND t.typowner = current_user::regrole
          AND t.typtype IN ('e', 'd', 'r', 'm', 'c')
          AND (t.typrelid = 0 OR (SELECT relkind FROM pg_class WHERE oid = t.typrelid) = 'c')
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.classid = 'pg_type'::regclass AND d.objid = t.oid
                            AND d.deptype = 'e')
      LOOP
        EXECUTE format('DROP %s IF EXISTS %s CASCADE', r.kind, r.name);
      END LOOP;
    END
    $wipe$;
    """
  end

  defp describe(%Postgrex.Error{postgres: %{message: message}}), do: message
  defp describe(%DBConnection.ConnectionError{message: message}), do: message
  defp describe(%{__exception__: true} = error), do: Exception.message(error)
  defp describe(other), do: inspect(other)
end
