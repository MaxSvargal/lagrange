defmodule Lagrange.Hosting.Credentials do
  @moduledoc """
  The credential the sandbox already holds, handed to the application inside it.

  ## Issuing stays in provisioning

  `Lagrange.Hosting.Provision`'s saga created one database and one least-privilege
  role at provision time and persisted the secret as
  `Lagrange.Hosting.SandboxCredential`. This module reads that row. When a
  sandbox's application reads `LAGRANGE_DB_` and the row is missing, `ensure/1`
  asks `Provision.reissue/1` for it: a second provisioning path is a second
  place tenancy can be wrong.

  ## Two hostnames, deliberately

  The database server is reached by two parties over two names:

    * the **host** checks reachability over `config :lagrange_hosting, :sandbox_database`'s
      own hostname — the same configuration `Lagrange.Hosting.DataStore` issues
      credentials over, so the check proves the credential works against the
      server that issued it;

    * the **sandbox** reaches it over `:host_from_sandbox`, because a container
      on Docker's bridge network resolves `localhost` to itself.
      `Lagrange.Hosting.Routing.RouteSource`'s `:sandbox_host` is the same deployment fact
      pointed the other way, and it is named the same way here.

  `:port_from_sandbox` is the sandbox's port when it differs from the host's:
  a server in a container published on the host's loopback, reached from a
  sandbox on the same bridge at the container's own address and port. Rootless
  Docker gives a bridge container no route to the host's loopback.

  ## The credential is written into the workspace

  As `LAGRANGE_DB_*` environment for the application to read at boot
  (`config/runtime.exs`), written under its old names too for an application
  generated before them (`deployment/FR-121`), in a `0600` file in the workspace, the sandbox's own
  bind mount. No connection string exists anywhere: five discrete values are
  written and read. The tenant's application can read its own credential,
  which it needs to connect to its own database.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.EnvFile
  alias Lagrange.Hosting.SandboxCredential

  require Ash.Query
  require Logger

  defmodule Credential do
    @moduledoc """
    What the application inside the sandbox needs in order to reach its
    database. `secret` is redacted by the `Inspect` implementation, for the
    reason `Lagrange.Hosting.CredentialProbe.Credential` gives: the failure paths
    are where credentials leak.
    """

    @enforce_keys [:host, :host_from_sandbox, :port, :database, :role, :secret]
    defstruct [:host, :host_from_sandbox, :port, :port_from_sandbox, :database, :role, :secret]

    @type t :: %__MODULE__{
            host: String.t(),
            host_from_sandbox: String.t(),
            port: pos_integer(),
            port_from_sandbox: pos_integer() | nil,
            database: String.t(),
            role: String.t(),
            secret: String.t()
          }

    defimpl Inspect do
      import Inspect.Algebra

      def inspect(%{role: role, database: database}, opts) do
        concat([
          "#Lagrange.Hosting.Credentials.Credential<role: ",
          to_doc(role, opts),
          ", database: ",
          to_doc(database, opts),
          ", secret: [REDACTED]>"
        ])
      end
    end
  end

  @env_file ".lagrange-db.env"
  @old_env_file ".axonn-db.env"

  @doc "The file the credential is written to, relative to the workspace root."
  @spec env_file() :: String.t()
  def env_file, do: @env_file

  @doc false
  @spec source_optional(String.t()) :: String.t()
  def source_optional(workspace),
    do: EnvFile.source_optional(workspace, @env_file, @old_env_file)

  @doc """
  Reads the credential provisioning issued for this sandbox.

  Refuses when there is none: a sandbox with no credential has not been
  provisioned, and generating against a database nobody created is the second
  provisioning path the proposal forbids.
  """
  @spec fetch(String.t()) :: {:ok, Credential.t()} | {:error, term()}
  def fetch(sandbox_id) when is_binary(sandbox_id) do
    SandboxCredential
    |> Ash.Query.filter(sandbox_id == ^sandbox_id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, [credential]} -> {:ok, build(credential)}
      {:ok, []} -> {:error, {:no_credential, sandbox_id}}
      {:error, reason} -> {:error, {:no_credential, reason}}
    end
  end

  @doc """
  Proves the database answers to this credential, from the host.

  It runs **before** anything writes a migration, so a connection failure cannot
  leave behind migrations describing a schema no database ever received.
  """
  @spec reachable(Credential.t()) :: :ok | {:error, {:database_unreachable, String.t()}}
  def reachable(%Credential{} = credential) do
    case DataStore.connect_as(credential.role, credential.secret, credential.database) do
      {:ok, conn} ->
        DataStore.close(conn)
        :ok

      {:error, reason} ->
        {:error,
         {:database_unreachable,
          "the database #{credential.database} did not answer to the credential " <>
            "issued for this sandbox: #{describe(reason)}"}}
    end
  end

  @doc """
  Writes the credential into the workspace as the environment the application
  reads at boot. Returns the absolute path written. `:host` adds the
  `PHX_HOST` a release's endpoint builds its URLs from (`sandbox/FR-289`).
  """
  @spec install(String.t(), Credential.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def install(workspace, %Credential{} = credential, opts \\ []) when is_binary(workspace) do
    host =
      case Keyword.get(opts, :host) do
        host when is_binary(host) -> "PHX_HOST=#{host}\n"
        _none -> ""
      end

    text = env(credential) <> host

    with :ok <- File.mkdir_p(workspace) do
      EnvFile.write(workspace, @env_file, @old_env_file, text)
    end
  end

  @doc """
  Installs the sandbox's credential when its workspace does not hold it yet.

  A command or a start can run before generation has installed it. A sandbox
  with no credential whose application reads none is left as it is; one whose
  `config/runtime.exs` reads `LAGRANGE_DB_` is issued one, and the repair logged.
  """
  @spec ensure(struct()) :: :ok
  def ensure(%{id: id, workspace_path: workspace} = record)
      when is_binary(id) and is_binary(workspace) do
    with false <- File.exists?(Path.join(workspace, @env_file)),
         true <- File.dir?(workspace),
         {:ok, credential} <- fetch_or_repair(record) do
      install(workspace, credential)
    end

    :ok
  end

  def ensure(_record), do: :ok

  defp fetch_or_repair(%{id: id, workspace_path: workspace} = record) do
    with {:error, {:no_credential, _}} = missing <- fetch(id) do
      if reads_credential?(workspace), do: repair(record), else: missing
    end
  end

  @doc false
  @spec reads_credential?(String.t()) :: boolean()
  def reads_credential?(workspace) do
    case File.read(Path.join(workspace, "config/runtime.exs")) do
      {:ok, source} -> String.contains?(source, ["LAGRANGE_DB_", "AXONN_DB_"])
      {:error, _absent} -> false
    end
  end

  defp repair(%{id: id} = record) do
    case Lagrange.Hosting.Provision.reissue(record) do
      {:ok, _credential} ->
        Logger.warning("sandbox #{id} issued a missing database credential")
        fetch(id)

      {:error, reason} = error ->
        Logger.error(
          "sandbox #{id} has no database credential and none could be issued: " <>
            inspect(reason)
        )

        error
    end
  end

  @doc """
  The migration versions the sandbox's database has applied.

  Read from the host over the sandbox's own credential, and empty when the
  database holds no `schema_migrations` table at all -- which is what a
  database that has never been migrated looks like, not an error.

  the product's generation reads this on both sides of a migration
  run so that a failure rolls back exactly what that run applied.
  """
  @spec applied_versions(Credential.t()) :: [integer()]
  def applied_versions(%Credential{} = credential) do
    case DataStore.connect_as(credential.role, credential.secret, credential.database) do
      {:ok, conn} ->
        versions =
          case Postgrex.query(conn, "SELECT version FROM public.schema_migrations", []) do
            {:ok, %Postgrex.Result{rows: rows}} -> rows |> List.flatten() |> Enum.sort()
            {:error, _no_such_table} -> []
          end

        DataStore.close(conn)
        versions

      {:error, _unreachable} ->
        []
    end
  end

  @doc """
  A shell command that runs `command` inside the sandbox with the credential in
  its environment.

  `dir` is where the command runs. The credential is always the one at the
  workspace root: a publish builds in a slot under it, and
  the environment has one credential whichever slot is building.

  Public because every step of generation runs this way and the file's name
  must be one fact: a command that forgot to source it fails with
  `System.fetch_env!/1` raising at boot, in the container's log.
  """
  @spec with_env(String.t(), String.t()) :: String.t()
  def with_env(command, dir \\ "/workspace") do
    "set -a; if [ -f /workspace/#{@env_file} ]; then . /workspace/#{@env_file}; " <>
      "else . /workspace/#{@old_env_file}; fi; set +a; cd #{dir} && #{command}"
  end

  @doc """
  The same, for a command that must run whether or not the credential is there.

  ⚠️ Starting the application is the case this exists for, and the failure it
  prevents is silent: a generated `config/runtime.exs` reads its credential
  with `System.fetch_env!/1`, so an application started without the
  environment raises at boot, in the container's log, while the sandbox is
  running and reachable and answering nothing. An application with no backend
  has no `runtime.exs` and does not care either way.
  """
  @spec with_optional_env(String.t(), String.t()) :: String.t()
  def with_optional_env(command, dir \\ "/workspace") do
    "set -a; #{source_optional("/workspace")}; set +a; cd #{dir} && #{command}"
  end

  defp env(%Credential{} = credential) do
    port = credential.port_from_sandbox || credential.port

    """
    LAGRANGE_DB_HOST=#{credential.host_from_sandbox}
    LAGRANGE_DB_PORT=#{port}
    LAGRANGE_DB_NAME=#{credential.database}
    LAGRANGE_DB_USER=#{credential.role}
    LAGRANGE_DB_PASSWORD=#{credential.secret}
    LAGRANGE_SECRET_KEY_BASE=#{secret_key_base(credential)}
    AXONN_DB_HOST=#{credential.host_from_sandbox}
    AXONN_DB_PORT=#{port}
    AXONN_DB_NAME=#{credential.database}
    AXONN_DB_USER=#{credential.role}
    AXONN_DB_PASSWORD=#{credential.secret}
    AXONN_SECRET_KEY_BASE=#{secret_key_base(credential)}
    """
  end

  @doc """
  The application's own `secret_key_base`: stable across restarts and
  publishes, different for every sandbox, and unknown to its visitors.
  """
  @spec secret_key_base(Credential.t()) :: String.t()
  def secret_key_base(%Credential{} = credential) do
    :hmac
    |> :crypto.mac(:sha512, credential.secret, "axonn secret_key_base " <> credential.database)
    |> Base.url_encode64(padding: false)
  end

  defp build(credential) do
    config = Lagrange.Config.fetch_env!(:lagrange_hosting, :sandbox_database)

    %Credential{
      # ⚠️ `:hostname` OR `:socket_dir`: `config/runtime.exs` sets one, never
      # both (an absolute `LAGRANGE_DB_HOST` is a pgbouncer socket directory), so
      # `fetch!(:hostname)` raises on the production host.
      host: Keyword.get(config, :hostname) || Keyword.fetch!(config, :socket_dir),
      host_from_sandbox: own_setting(:host_from_sandbox, "host.docker.internal"),
      port: Keyword.fetch!(config, :port),
      port_from_sandbox: own_setting(:port_from_sandbox, nil),
      database: credential.data_store_ref,
      role: credential.role_name,
      secret: to_string(credential.secret)
    }
  end

  defp own_setting(key, default) do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end

  # Postgrex errors carry the server's own message, which is the part worth
  # showing a person: "role does not exist" and "connection refused" call for
  # different acts.
  defp describe(%Postgrex.Error{postgres: %{message: message}}), do: message
  defp describe(%DBConnection.ConnectionError{message: message}), do: message
  defp describe(reason) when is_binary(reason), do: reason
  defp describe(reason), do: inspect(reason)
end
