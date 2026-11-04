defmodule Lagrange.Platform.Release.Database do
  @moduledoc """
  A product database's bootstrap SQL, callable with no Mix loaded
  (`platform/FR-050`).

  Callers: `Lagrange.Platform.Release`, `mix lagrange.db.roles` and
  `mix lagrange.db.own`.

  Every function takes connection options and nothing else. The caller decides
  which server and which identity, which matters in production, where the
  platform and a product's tenant applications may live on different clusters.

  The application role may read and write the product's tables and run its
  migrations; it may not create or drop databases or roles. A superuser passes
  every check, so running as one hides this separation, and its connection
  succeeds even when the pool is exhausted.
  """
  @moduledoc tier: :public

  @type conn_opts :: keyword()

  @doc """
  Connection options for the bootstrap superuser on the server `target`
  addresses, or `nil` when `<prefix>_SUPERUSER` is unset and no default is
  given. `prefix:` names the server's variables, `LAGRANGE_DB` unless the caller
  works on another: tenant provisioning passes `LAGRANGE_TENANT_DB`.

  The Mix tasks pass `default: "postgres"`, the local and CI identity. The
  release passes none, so production never guesses a superuser.
  """
  @spec superuser_config(conn_opts(), keyword()) :: conn_opts() | nil
  def superuser_config(target, opts \\ []) do
    prefix = Keyword.get(opts, :prefix, "LAGRANGE_DB")

    case Lagrange.Env.get(prefix <> "_SUPERUSER") || opts[:default] do
      nil ->
        nil

      username ->
        target
        |> Keyword.take([:hostname, :port, :socket_dir, :ssl])
        |> Keyword.merge(
          username: username,
          password:
            Lagrange.Env.get(prefix <> "_SUPERPASS", opts[:default_password] || "postgres"),
          database: "postgres"
        )
    end
  end

  @doc """
  Creates the application role and the product database, and revokes
  `PUBLIC`'s `CONNECT` on it, as the superuser `app_super` on the repo's
  server.

  Idempotent: an existing role has its attributes and password reasserted, so
  a hand-made role with the wrong attributes is corrected.

  Returns the lines it would report, or the first failure.
  """
  @spec roles(conn_opts(), conn_opts()) :: {:ok, [String.t()]} | {:error, term()}
  def roles(app_super, repo) do
    with {:ok, lines} <- with_conn(app_super, &platform_role_and_database(&1, repo)),
         {:ok, revoked} <- revoke_public(Keyword.put(app_super, :database, repo[:database])) do
      {:ok, lines ++ [revoked]}
    end
  end

  @doc """
  Creates or reasserts the login role `role` names (`:username`, `:password`)
  as the superuser `super`. `bootstrap: true` gives it `CREATEDB CREATEROLE`;
  `false` withholds both.
  """
  @spec role(conn_opts(), conn_opts(), bootstrap: boolean()) ::
          {:ok, String.t()} | {:error, term()}
  def role(super, role, bootstrap: bootstrap),
    do: with_conn(super, &upsert_role(&1, role, bootstrap: bootstrap))

  @doc """
  Revokes `CONNECT` on the database `owner` connects to from `PUBLIC`, then
  reads it back: PostgreSQL answers success with only a warning when the
  revoking role does not own the database.
  """
  @spec revoke_public(conn_opts()) :: {:ok, String.t()} | {:error, term()}
  def revoke_public(owner) do
    database = owner[:database]

    with :ok <- validate_identifier(database),
         {:ok, still} <- with_conn(owner, &revoke_and_read(&1, database)) do
      if still do
        {:error,
         {:revoke_ineffective,
          "REVOKE CONNECT ON DATABASE #{inspect(database)} FROM PUBLIC reported success " <>
            "but PUBLIC still holds CONNECT: #{inspect(owner[:username])} does not own " <>
            "#{inspect(database)}"}}
      else
        {:ok, "database #{database}: CONNECT revoked from PUBLIC (013-FR-009)"}
      end
    end
  end

  defp revoke_and_read(conn, database) do
    _ = Postgrex.query(conn, ~s(REVOKE CONNECT ON DATABASE "#{database}" FROM PUBLIC), [])

    with {:ok, %{rows: [[still]]}} <-
           Postgrex.query(conn, "SELECT has_database_privilege('public', $1, 'CONNECT')", [
             database
           ]),
         do: {:ok, still}
  end

  # Created here by the superuser, not by `ecto.create`, which connects as the
  # application role, and that role cannot create databases.
  defp platform_role_and_database(conn, repo) do
    with {:ok, role} <- upsert_role(conn, repo, bootstrap: false),
         {:ok, database} <- create_database(conn, repo[:database], repo[:username]) do
      {:ok, [role, database]}
    end
  end

  @doc """
  Makes `owner` the owner of every public table and sequence of the database
  `admin` connects to.

  ## Why ownership rather than grants

  `GRANT ALL` is not enough for two things the platform relies on:

    * `TRUNCATE ... RESTART IDENTITY` needs ownership of the table's
      sequence, and test cleanup uses it;
    * `ALTER TABLE` during a migration needs ownership of the table.
  """
  @spec own(conn_opts(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def own(admin, owner) do
    with :ok <- validate_identifier(owner),
         {:ok, _} <- with_conn(admin, &Postgrex.query(&1, own_sql(owner), [])) do
      {:ok, "public tables and sequences in #{admin[:database]} now owned by #{owner}"}
    end
  end

  defp own_sql(owner) do
    """
    DO $$
    DECLARE r record;
    BEGIN
      FOR r IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
        EXECUTE format('ALTER TABLE public.%I OWNER TO "#{owner}"', r.tablename);
      END LOOP;
      FOR r IN SELECT sequencename FROM pg_sequences WHERE schemaname = 'public' LOOP
        EXECUTE format('ALTER SEQUENCE public.%I OWNER TO "#{owner}"', r.sequencename);
      END LOOP;
      EXECUTE 'GRANT ALL ON SCHEMA public TO "#{owner}"';
    END
    $$;
    """
  end

  @doc """
  Reads back, as the release's own credential, every effect the chain before it
  was supposed to have.

  It does not trust that `roles` and `own` ran (a host may bootstrap the
  database itself); it looks, and refuses to serve when they did not.

    * the credential is not a superuser and holds neither `CREATEDB` nor
      `CREATEROLE`;
    * `PUBLIC` holds no `CONNECT` on the platform database;
    * every public table and sequence is owned by the credential, which the
      migrations and `TRUNCATE ... RESTART IDENTITY` both need.
  """
  @spec verify(conn_opts()) :: {:ok, String.t()} | {:error, String.t()}
  def verify(repo) do
    with {:ok, facts} <- with_conn(repo, &read_facts/1) do
      case problems(facts, repo) do
        [] ->
          {:ok,
           "#{repo[:username]} owns #{repo[:database]}, holds no bootstrap privilege, " <>
             "PUBLIC is revoked"}

        problems ->
          {:error, Enum.join(problems, "\n")}
      end
    end
  end

  defp read_facts(conn) do
    with {:ok, %{rows: [[super, createdb, createrole]]}} <-
           Postgrex.query(
             conn,
             "SELECT rolsuper, rolcreatedb, rolcreaterole FROM pg_roles WHERE rolname = current_user",
             []
           ),
         {:ok, %{rows: [[public_connect]]}} <-
           Postgrex.query(
             conn,
             "SELECT has_database_privilege('public', current_database(), 'CONNECT')",
             []
           ),
         {:ok, %{rows: foreign}} <-
           Postgrex.query(
             conn,
             """
             SELECT c.relname, pg_get_userbyid(c.relowner)
             FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
             WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'S')
               AND c.relowner <> (SELECT oid FROM pg_roles WHERE rolname = current_user)
             ORDER BY 1
             """,
             []
           ) do
      {:ok,
       %{
         super: super,
         createdb: createdb,
         createrole: createrole,
         public_connect: public_connect,
         foreign: foreign
       }}
    end
  end

  defp problems(facts, repo) do
    user = repo[:username]

    [
      facts.super && "#{user} is a SUPERUSER",
      facts.createdb && "#{user} holds CREATEDB",
      facts.createrole && "#{user} holds CREATEROLE",
      facts.public_connect &&
        "PUBLIC still holds CONNECT on #{repo[:database]}",
      facts.foreign != [] && foreign_line(facts.foreign, user)
    ]
    |> Enum.filter(&is_binary/1)
  end

  defp foreign_line(foreign, user) do
    "#{length(foreign)} relation(s) not owned by #{user}: " <>
      Enum.map_join(Enum.take(foreign, 5), ", ", fn [rel, owner] -> "#{rel} (#{owner})" end)
  end

  @doc """
  Runs `fun` with a Postgrex connection opened from `opts`, and closes it.
  A refused handshake is returned as `{:error, reason}`, not raised.
  """
  @spec with_conn(conn_opts(), (pid() -> result)) :: result | {:error, term()}
        when result: term()
  def with_conn(opts, fun) do
    opts =
      opts
      |> Keyword.take([
        :hostname,
        :port,
        :socket_dir,
        :database,
        :username,
        :password,
        :ssl,
        :parameters
      ])
      |> Keyword.merge(backoff_type: :stop, max_restarts: 0)

    # A refused handshake with `backoff_type: :stop` arrives as an EXIT; trapped
    # in a throwaway process so the caller's own exit semantics are untouched.
    task =
      Task.async(fn ->
        Process.flag(:trap_exit, true)

        with {:ok, conn} <- Postgrex.start_link(opts),
             :ok <- await_handshake(conn) do
          try do
            fun.(conn)
          catch
            :exit, reason -> {:error, {:connection_lost, reason}}
          after
            stop_quietly(conn)
          end
          |> prefer_refusal(conn)
        end
      end)

    Task.await(task, :infinity)
  end

  # A refusal slower than `await_handshake/1`'s window lands mid-step: the
  # step then fails on a dead connection, and the refusal is the reason to name.
  defp prefer_refusal({:error, _} = error, conn) do
    receive do
      {:EXIT, ^conn, reason} when reason != :normal -> {:error, refusal(reason)}
    after
      0 -> error
    end
  end

  defp prefer_refusal(result, _conn), do: result

  defp stop_quietly(conn) do
    GenServer.stop(conn)
  catch
    :exit, _ -> :ok
  end

  defp await_handshake(conn) do
    receive do
      {:EXIT, ^conn, reason} -> {:error, refusal(reason)}
    after
      250 -> :ok
    end
  end

  defp refusal({%Postgrex.Error{} = error, _stack}), do: error
  defp refusal(reason), do: {:connection_refused, reason}

  defp upsert_role(conn, role, bootstrap: bootstrap) do
    name = role[:username]

    attrs =
      if bootstrap, do: "CREATEDB CREATEROLE", else: "NOCREATEDB NOCREATEROLE"

    with :ok <- validate_identifier(name),
         {:ok, _} <- Postgrex.query(conn, upsert_sql(name, role[:password], attrs), []) do
      {:ok, "role #{name}: #{attrs}"}
    end
  end

  # A `DO` block, because PostgreSQL has no `CREATE ROLE IF NOT EXISTS`. An
  # existing role has its attributes reasserted, never left as found.
  defp upsert_sql(name, password, attrs) do
    secret = String.replace(to_string(password), "'", "''")

    """
    DO $$
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '#{name}') THEN
        CREATE ROLE "#{name}" LOGIN PASSWORD '#{secret}' #{attrs};
      ELSE
        ALTER ROLE "#{name}" LOGIN NOSUPERUSER PASSWORD '#{secret}' #{attrs};
      END IF;
    END
    $$;
    """
  end

  defp create_database(conn, database, owner) do
    with :ok <- validate_identifier(database) do
      conn
      |> Postgrex.query(~s(CREATE DATABASE "#{database}" OWNER "#{owner}"), [])
      |> created(conn, database, owner)
    end
  end

  defp created({:ok, _}, _conn, database, owner),
    do: {:ok, "database #{database}: created, owned by #{owner}"}

  defp created(
         {:error, %Postgrex.Error{postgres: %{code: :duplicate_database}}},
         conn,
         database,
         owner
       ) do
    case Postgrex.query(conn, ~s(ALTER DATABASE "#{database}" OWNER TO "#{owner}"), []) do
      {:ok, _} -> {:ok, "database #{database}: exists, owner reasserted"}
      error -> error
    end
  end

  # Anything else is a real failure and is returned, never swallowed.
  defp created(error, _conn, _database, _owner), do: error

  # Identifiers come from configuration and are interpolated into DDL, which
  # has no parameter form.
  defp validate_identifier(name) when is_binary(name) do
    if Regex.match?(~r/^[a-zA-Z_][a-zA-Z0-9_]{0,62}$/, name),
      do: :ok,
      else: {:error, {:invalid_identifier, name}}
  end

  defp validate_identifier(name), do: {:error, {:invalid_identifier, name}}
end
