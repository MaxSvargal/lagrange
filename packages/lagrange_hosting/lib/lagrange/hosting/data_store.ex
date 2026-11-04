defmodule Lagrange.Hosting.DataStore do
  @moduledoc """
  Creates, drops, and scopes a sandbox's own logical database.

  ## One database per sandbox, one role per sandbox

  A sandbox's credential is readable by tenant code, so containment comes
  from the credential **granting nothing anywhere else**:

      CREATE DATABASE sandbox_<id>;
      CREATE ROLE sandbox_<id> LOGIN PASSWORD '<generated>';
      REVOKE ALL ON DATABASE sandbox_<id> FROM PUBLIC;
      GRANT CONNECT ON DATABASE sandbox_<id> TO sandbox_<id>;
      REVOKE ALL ON SCHEMA public FROM PUBLIC;
      GRANT USAGE, CREATE ON SCHEMA public TO sandbox_<id>;

  The two `REVOKE ... FROM PUBLIC` statements are load-bearing: PostgreSQL
  grants `CONNECT` and `USAGE`/`CREATE` on `public` to `PUBLIC` by default, so
  without them every sandbox role reaches every sandbox database.

  Those revokes cover only databases this module creates; the platform database
  is revoked by `harden_platform_database/1`, and
  `platform_database_hardened?/1` lets the conformance suite fail when it is not.

  Every statement runs over a connection built from `config :lagrange_hosting,
  :sandbox_database`, never `Lagrange.Resource.repo/0`: the sandbox database server is a
  separate server in the deployment model, and a separate role, so a
  compromised application credential cannot create or drop databases.

  ## Identifiers are validated, not escaped

  `CREATE DATABASE` and `CREATE ROLE` take identifiers, which cannot be
  parameterised — no placeholder syntax exists for them, so the name is
  interpolated into the statement. Rather than quote-escaping, this module
  **derives** every identifier from a UUID and refuses anything that does not
  match `~r/^sandbox_[0-9a-f_]+$/`. A derived name that fails its own pattern is
  a bug in derivation, and the refusal says so.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting.DataStore.Connection
  alias Lagrange.Hosting.DataStore.Dump
  alias Lagrange.Hosting.OperationLog

  @identifier ~r/^sandbox_[0-9a-f_]{8,60}$/

  @extensions LagrangeApp.Extensions.postgres()

  @unavailable [:feature_not_supported, :undefined_file, :insufficient_privilege]

  # The pattern is a bound parameter rather than interpolated: unlike an
  # identifier in DDL, a `LIKE` operand has a placeholder form, so it uses one.
  @like_sandbox "sandbox\\_%"

  @creating [:lagrange, :hosting, :data_store, :creating]

  @databases_query """
  SELECT datname FROM pg_database
  WHERE datname LIKE $1 AND NOT datistemplate
  """

  @roles_query """
  SELECT rolname FROM pg_roles
  WHERE rolname LIKE $1 AND rolcanlogin
  """

  @doc """
  The database and role name for a sandbox id.

  Derived rather than stored so the two can never disagree, and lowercased
  because PostgreSQL folds unquoted identifiers to lower case — a name that
  differs only in case would be created once and looked up as something else.
  """
  @spec identifier(String.t()) :: String.t()
  def identifier(sandbox_id) do
    "sandbox_" <> (sandbox_id |> String.downcase() |> String.replace(~r/[^0-9a-f]/, "_"))
  end

  @doc """
  Creates the sandbox's database and its scoped `LOGIN` role.

  Returns `{:ok, %{data_store_ref: ..., placement: ..., role: ..., secret: ...,
  missing_extensions: [...]}}`: the extensions of `extensions/0` the server
  could not create (`sandbox/FR-247`).
  The secret is generated here and never derived from the sandbox id — a
  derivable password is not a password.
  """
  @spec create(String.t(), map()) :: {:ok, map()} | {:error, term()}
  def create(sandbox_id, attribution \\ %{}) do
    started_at = System.monotonic_time(:millisecond)
    result = do_create(sandbox_id)

    with {:ok, %{missing_extensions: missing}} <- result do
      record_missing(attribution[:environment_ref], missing)
    end

    audit(:create_data_store, sandbox_id, attribution, result, started_at)
    result
  end

  @doc "The extensions every sandbox database is created with (`sandbox/FR-247`)."
  @spec extensions() :: [String.t()]
  def extensions, do: @extensions

  @doc "The extensions the server could not create for `environment_ref`'s database."
  @spec missing_extensions(String.t() | nil) :: [String.t()]
  def missing_extensions(nil), do: []

  def missing_extensions(environment_ref) do
    case Ash.get(Lagrange.Hosting.Environment, environment_ref, authorize?: false) do
      {:ok, %{missing_extensions: missing}} -> missing
      _ -> []
    end
  end

  defp record_missing(nil, _missing), do: :ok

  defp record_missing(environment_ref, missing) do
    with {:ok, environment} <-
           Ash.get(Lagrange.Hosting.Environment, environment_ref, authorize?: false),
         {:ok, _} <-
           Ash.update(environment, %{missing_extensions: missing},
             action: :record_missing_extensions,
             authorize?: false
           ) do
      :ok
    else
      error ->
        Logger.warning(
          "missing extensions not recorded for #{environment_ref}: #{inspect(error)}"
        )

        :ok
    end
  end

  defp do_create(sandbox_id) do
    name = identifier(sandbox_id)
    secret = generate_secret()

    with :ok <- validate_identifier(name),
         :ok <- :telemetry.execute(@creating, %{count: 1}, %{name: name}),
         :ok <- Connection.with_connection(:maintenance, &provision(&1, name, secret)),
         # Schema-level grants must run *inside* the new database: `REVOKE ...
         # ON SCHEMA public` acts on the schema of whichever database the
         # connection is attached to, so running it on the maintenance
         # connection would revoke on the wrong one and silently leave the
         # sandbox's `public` schema open.
         {:ok, missing} <-
           Connection.with_connection({:database, name}, &scope_schema(&1, name)) do
      {:ok,
       %{
         data_store_ref: name,
         placement: placement(),
         role: name,
         secret: secret,
         missing_extensions: missing
       }}
    end
  end

  defp provision(conn, name, secret) do
    with :ok <- create_database(conn, name) do
      create_role(conn, name, secret)
    end
  end

  @doc """
  Drops the sandbox's database and role.

  Idempotent: dropping something already gone returns `:ok`. Cleanup runs from
  crash-recovery sweeps, which act on resources that may already be absent,
  and a sweep that errors on "already gone" is a sweep that gets switched off.
  """
  @spec destroy(String.t(), map()) :: :ok | {:error, term()}
  def destroy(sandbox_id, attribution \\ %{}) do
    started_at = System.monotonic_time(:millisecond)
    result = do_destroy(sandbox_id)
    audit(:destroy_data_store, sandbox_id, attribution, result, started_at)
    result
  end

  defp do_destroy(sandbox_id), do: do_drop(identifier(sandbox_id))

  @doc """
  Drops a database and role named by identifier rather than by sandbox id.

  `identifier/1` cannot be run backwards: a uuid's dashes and an id that
  contained underscores produce the same name, so a name read out of
  `pg_database` by `Lagrange.Hosting.ReapStorage` has no sandbox id to hand
  `destroy/2`. This shares the same private drop, so there is one path that
  terminates sessions, drops database and role, and tolerates absence — the
  two differ only in what they audit against: a sandbox id where one is known,
  the identifier where it is not.
  """
  @spec drop_by_identifier(String.t(), map()) :: :ok | {:error, term()}
  def drop_by_identifier(identifier, attribution \\ %{}) when is_binary(identifier) do
    started_at = System.monotonic_time(:millisecond)
    result = do_drop(identifier)
    audit(:destroy_data_store, identifier, attribution, result, started_at)
    result
  end

  defp do_drop(name) do
    with :ok <- validate_identifier(name),
         :ok <- refuse_reserved_database(name) do
      Connection.with_connection(:maintenance, &drop(&1, name))
    end
  end

  # ⚠️ Belt and braces over `validate_identifier/1`: neither reserved database
  # can match `sandbox_<hex>`, and this costs one string comparison.
  defp refuse_reserved_database(name) do
    reserved = [platform_database(), to_string(Keyword.fetch!(config(), :maintenance_database))]

    if name in reserved do
      {:error,
       {:reserved_database,
        "#{inspect(name)} is the platform or maintenance database; refusing to drop it"}}
    else
      :ok
    end
  end

  @doc """
  Every `sandbox_%` database and login role the **sandbox** cluster holds.

  The ground truth the reaper compares the registry against. Deliberately the
  catalog rather than any inventory the platform maintains itself: a
  platform-maintained inventory has the same failure mode as the registry — it
  is a record, and an orphan is defined by the record being wrong.

  Runs over `with_connection(:maintenance, …)`, built from `config :lagrange_hosting,
  :sandbox_database`, never `Lagrange.Resource.repo/0` — that would point a query whose
  answers feed a `DROP DATABASE` at the control plane's own server.

  `LIKE 'sandbox\\_%'` is a prefix, not the identifier contract, so every
  candidate also passes `validate_identifier/1`: a `sandbox_things` database
  somebody else created on a shared cluster is invisible here.
  """
  @spec inventory() :: {:ok, %{databases: [String.t()], roles: [String.t()]}} | {:error, term()}
  def inventory do
    Connection.with_connection(:maintenance, fn conn ->
      with {:ok, databases} <- catalog(conn, @databases_query),
           {:ok, roles} <- catalog(conn, @roles_query) do
        {:ok, %{databases: databases, roles: roles}}
      end
    end)
  end

  defp catalog(conn, statement) do
    case Postgrex.query(conn, statement, [@like_sandbox]) do
      {:ok, %{rows: rows}} ->
        {:ok,
         rows
         |> Enum.map(fn [name] -> name end)
         |> Enum.filter(&(validate_identifier(&1) == :ok))
         |> Enum.sort()}

      {:error, error} ->
        {:error, error}
    end
  end

  defp drop(conn, name) do
    # Sessions still attached would make DROP DATABASE fail; terminating them
    # first is what makes destroy retry-safe in practice rather than only in
    # principle.
    _ = terminate_connections(conn, name)
    r1 = run(conn, ~s(DROP DATABASE IF EXISTS "#{name}"))
    r2 = run(conn, ~s(DROP ROLE IF EXISTS "#{name}"))

    case {r1, r2} do
      {:ok, :ok} -> :ok
      {{:error, e}, _} -> {:error, e}
      {_, {:error, e}} -> {:error, e}
    end
  end

  @doc """
  Replaces the role's password, leaving the database and the role in place.

  `ALTER ROLE ... PASSWORD` changes only the secret, so every grant the role
  already holds survives — the property that makes rotation cheap enough to
  do routinely.
  """
  @spec rotate(String.t()) :: {:ok, String.t()} | {:error, term()}
  def rotate(sandbox_id) do
    name = identifier(sandbox_id)
    secret = generate_secret()

    statement = ~s(ALTER ROLE "#{name}" WITH PASSWORD '#{escape_literal(secret)}')

    with :ok <- validate_identifier(name),
         :ok <- Connection.with_connection(:maintenance, &run(&1, statement)) do
      {:ok, secret}
    end
  end

  @doc """
  Captures one tenant store to `path` as its own role.

  The bytes only -- whether a capture is restorable is
  `Lagrange.Hosting.StoreSnapshot`'s to say. See `Lagrange.Hosting.DataStore.Dump`.
  """
  @spec capture(Dump.store(), String.t()) ::
          {:ok, %{size_bytes: non_neg_integer(), sha256: String.t(), tools: String.t()}}
          | {:error, term()}
  defdelegate capture(store, path), to: Dump

  @doc """
  Replaces a tenant store's contents with the dump at `path`, in one
  transaction, after checking the file against the size and SHA-256 its
  capture recorded. See `Lagrange.Hosting.DataStore.Dump`.
  """
  @spec restore(Dump.store(), String.t(), %{size_bytes: integer(), sha256: String.t()}) ::
          :ok | {:error, term()}
  defdelegate restore(store, path, expected), to: Dump

  @doc """
  Revokes `CONNECT` on the platform database from `PUBLIC`, on a connection
  the CALLER chooses.

  The `:sandbox_database` configuration is the provisioner's cluster, which is
  only *coincidentally* the platform's cluster — on a production host the
  platform and the tenant applications run on separate PostgreSQL instances,
  and a connection built from the sandbox config would revoke `CONNECT` on a
  database that does not exist there.

  ⚠️ The revoke and the read-back share ONE connection: two connections would
  let a session revoke, another read, and the answer describe a view the
  revoke never happened in.

  The caller supplies ownership, not superuser. PostgreSQL requires the
  database's OWNER (or a superuser) for this `REVOKE` to have an effect -- a
  non-owner gets `WARNING: no privileges could be revoked` and a success
  return, which is the silent no-op documented above. On the production host
  the release's own credential owns the platform database, so passing
  `Lagrange.Resource.repo().config()` is correct and not a privilege shortcut.
  """
  @spec harden_platform_database(keyword()) :: :ok | {:error, term()}
  def harden_platform_database(conn_opts) when is_list(conn_opts) do
    platform = conn_opts |> Keyword.fetch!(:database) |> to_string()

    with :ok <- validate_platform_identifier(platform),
         {:ok, conn} <- Connection.start_connection(connectable(conn_opts)) do
      # The REVOKE's own result is discarded and its effect is read back:
      # run by a role that does not own the database, PostgreSQL answers
      # `WARNING: no privileges could be revoked` and returns success.
      _ = run(conn, ~s(REVOKE CONNECT ON DATABASE "#{platform}" FROM PUBLIC))
      hardened = hardened_on?(conn, platform)
      Connection.close(conn)

      if hardened do
        :ok
      else
        {:error,
         {:revoke_ineffective,
          """
          REVOKE CONNECT ON DATABASE #{inspect(platform)} FROM PUBLIC reported
          success but PUBLIC still holds CONNECT.

          PostgreSQL warns rather than errors when the revoking role does not own
          the database, so the statement "succeeds" while changing nothing. The
          connection this ran on belongs to #{inspect(Keyword.get(conn_opts, :username))};
          that role does not own #{inspect(platform)}.

          Until it is run by the owner, every sandbox credential can connect to
          the platform database -- 013-FR-009.
          """}}
      end
    end
  end

  @doc """
  Whether `PUBLIC` no longer holds `CONNECT` on the database the caller names.

  Asked on the caller's connection: on a split deployment the
  `:sandbox_database` cluster is the wrong one.
  """
  @spec platform_database_hardened?(keyword()) :: boolean()
  def platform_database_hardened?(conn_opts) when is_list(conn_opts) do
    platform = conn_opts |> Keyword.fetch!(:database) |> to_string()

    case Connection.start_connection(connectable(conn_opts)) do
      {:ok, conn} ->
        result = hardened_on?(conn, platform)
        Connection.close(conn)
        result

      _ ->
        false
    end
  end

  @doc "The control plane's own database, read from `Lagrange.Resource.repo/0`'s configuration."
  @spec platform_database() :: String.t()
  def platform_database do
    Lagrange.Resource.repo().config() |> Keyword.fetch!(:database) |> to_string()
  end

  @doc "Which sandbox database server holds new sandboxes."
  @spec placement() :: String.t()
  def placement do
    cfg = config()
    # See `Lagrange.Hosting.Credentials`: one of `:hostname` and
    # `:socket_dir` is set, and on the production host it is the socket.
    address = Keyword.get(cfg, :hostname) || Keyword.fetch!(cfg, :socket_dir)
    "#{address}:#{Keyword.fetch!(cfg, :port)}"
  end

  # -- internals --------------------------------------------------------------

  @doc false

  def config, do: Lagrange.Config.fetch_env!(:lagrange_hosting, :sandbox_database)

  defp create_database(conn, name) do
    case run(conn, ~s(CREATE DATABASE "#{name}")) do
      :ok -> :ok
      # Idempotent one layer down: a retried provision must not fail because
      # the previous attempt got this far.
      {:error, %Postgrex.Error{postgres: %{code: :duplicate_database}}} -> :ok
      error -> error
    end
  end

  defp create_role(conn, name, secret) do
    statement = ~s(CREATE ROLE "#{name}" LOGIN PASSWORD '#{escape_literal(secret)}')

    case run(conn, statement) do
      :ok ->
        grant_connect(conn, name)

      {:error, %Postgrex.Error{postgres: %{code: :duplicate_object}}} ->
        # Retry of a partial provision: adopt the role by resetting its secret,
        # so the credential this call returns is the one that works.
        with :ok <- run(conn, ~s(ALTER ROLE "#{name}" WITH PASSWORD '#{escape_literal(secret)}')) do
          grant_connect(conn, name)
        end

      error ->
        error
    end
  end

  defp grant_connect(conn, name) do
    # The revoke comes first and matters more than the grant. PostgreSQL grants
    # CONNECT on a new database to PUBLIC, so without this every sandbox role
    # can connect to every sandbox database -- and nothing observable differs
    # until someone tries.
    with :ok <- run(conn, ~s(REVOKE ALL ON DATABASE "#{name}" FROM PUBLIC)),
         :ok <- run(conn, ~s(GRANT CONNECT ON DATABASE "#{name}" TO "#{name}")) do
      :ok
    end
  end

  defp scope_schema(conn, name) do
    # Same shape, same reason: `public` grants USAGE and CREATE to PUBLIC by
    # default, which would let any role that got a connection create objects
    # here.
    with :ok <- run(conn, ~s(REVOKE ALL ON SCHEMA public FROM PUBLIC)),
         :ok <- run(conn, ~s(GRANT USAGE, CREATE ON SCHEMA public TO "#{name}")),
         :ok <- run(conn, ~s(ALTER ROLE "#{name}" SET search_path = public)) do
      create_extensions(conn)
    end
  end

  @doc false
  @spec create_extensions(pid()) :: {:ok, [String.t()]} | {:error, term()}
  def create_extensions(conn) do
    Enum.reduce_while(@extensions, {:ok, []}, fn extension, {:ok, missing} ->
      case run(conn, ~s(CREATE EXTENSION IF NOT EXISTS "#{extension}")) do
        :ok ->
          {:cont, {:ok, missing}}

        {:error, %Postgrex.Error{postgres: %{code: code}}} when code in @unavailable ->
          {:cont, {:ok, missing ++ [extension]}}

        error ->
          {:halt, error}
      end
    end)
  end

  defp terminate_connections(conn, name) do
    run(conn, """
    SELECT pg_terminate_backend(pid) FROM pg_stat_activity
    WHERE datname = '#{escape_literal(name)}' AND pid <> pg_backend_pid()
    """)
  end

  # Whether PUBLIC still holds CONNECT, asked ON A GIVEN CONNECTION.
  #
  # `has_database_privilege('public', ...)` rather than parsing `datacl`.
  #
  # The hand-rolled version of this check reads `datacl` and looks for a PUBLIC
  # entry -- and gets the fresh-database case backwards, because a **null**
  # `datacl` means the built-in defaults apply, which include CONNECT for
  # PUBLIC. "No ACL recorded" is the unhardened state, not the empty one, and a
  # check that treats null as "nothing granted" reports green on precisely the
  # database that is wide open.
  defp hardened_on?(conn, platform) do
    case Postgrex.query(
           conn,
           "SELECT has_database_privilege('public', $1, 'CONNECT')",
           [platform]
         ) do
      {:ok, %{rows: [[public_may_connect]]}} -> public_may_connect == false
      _ -> false
    end
  end

  # `Lagrange.Resource.repo().config()` carries Ecto keys `Postgrex.start_link/1` rejects.
  defp connectable(opts) do
    Keyword.take(opts, [
      :hostname,
      :port,
      :socket_dir,
      :socket,
      :database,
      :username,
      :password,
      :ssl,
      :parameters
    ])
  end

  defp run(conn, statement) do
    case Postgrex.query(conn, statement, []) do
      {:ok, _} -> :ok
      {:error, error} -> {:error, error}
    end
  end

  # The platform database name comes from configuration rather than from
  # derivation, so it gets its own, laxer pattern -- but still a pattern: it is
  # interpolated into DDL for the same unavoidable reason.
  defp validate_platform_identifier(name) do
    if Regex.match?(~r/^[a-zA-Z_][a-zA-Z0-9_]{0,62}$/, name) do
      :ok
    else
      {:error, {:invalid_identifier, "#{inspect(name)} is not a plain SQL identifier"}}
    end
  end

  defp validate_identifier(name) do
    if Regex.match?(@identifier, name) do
      :ok
    else
      # Derived, so a mismatch is a derivation bug rather than hostile input --
      # but it refuses rather than escaping, because an identifier is
      # interpolated into DDL and there is no parameter form to fall back to.
      {:error,
       {:invalid_identifier,
        "#{inspect(name)} is not a derived sandbox identifier; refusing to " <>
          "interpolate it into DDL"}}
    end
  end

  # Every database creation and destruction is recorded, attributable to the
  # tenant, project, and environment it was performed for.
  #
  # Deliberately separate from the record `Provision` writes for the sandbox
  # as a whole: an orphan sweep drops a database whose registry row is already
  # gone, which produces no sandbox-level record at all.
  defp audit(action, sandbox_id, attribution, result, started_at) do
    duration_ms = System.monotonic_time(:millisecond) - started_at

    OperationLog.record(
      action,
      %{
        # Falls back rather than skipping the write. An orphan sweep has no
        # owner to attribute to, and recording nothing would hide precisely the
        # deletion an auditor needs to see; `unattributed` says "we do not know"
        # where a missing row would say "this never happened".
        owner_ref: Map.get(attribution, :owner_ref) || "unattributed",
        project_ref: Map.get(attribution, :project_ref),
        environment_ref: Map.get(attribution, :environment_ref),
        sandbox_ref: sandbox_id,
        duration_ms: duration_ms,
        failure_detail: Map.get(attribution, :failure_detail)
      },
      result,
      &{:mechanism_error, inspect(&1)}
    )
  end

  defp generate_secret do
    32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
  end

  # Passwords go into `CREATE ROLE ... PASSWORD '...'`, which is a string
  # literal and also not parameterisable. Generated from base64 so it cannot
  # contain a quote, but escaped anyway: the generator is one edit away from
  # someone deciding the passwords should be memorable.
  defp escape_literal(value), do: String.replace(value, "'", "''")

  # Connections
  defdelegate connect_as(role, secret, database), to: Connection
  defdelegate query(conn, statement), to: Connection
  defdelegate close(conn), to: Connection
end
