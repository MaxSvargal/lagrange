defmodule Lagrange.Hosting.CredentialProbe do
  @moduledoc """
  the product's implementation of `ExSandbox.Conformance.Credentials.Probe`.

  `ex_sandbox`'s credentials conformance group takes a probe from the host; every
  callback acts against the live server, since a simulated answer makes the group
  meaningless.

  `read_credential/1` re-derives the role name from the sandbox id and returns the
  secret recorded at provisioning, never a cached value `rotate/1` would leave stale.
  """

  @behaviour ExSandbox.Conformance.Credentials.Probe

  alias Lagrange.Hosting.CredentialProbe.Secrets
  alias Lagrange.Hosting.DataStore

  defmodule Credential do
    @moduledoc """
    What a sandbox holds in order to reach its own store.

    `secret` is redacted by the `Inspect` implementation below rather than at
    each call site (`FR-021`). Redacting per-site fails the first time someone
    logs the struct without knowing they had to, and the failure paths — where
    an exception formats the whole term — are where credentials actually leak.
    """
    @enforce_keys [:role, :secret, :database]
    defstruct [:role, :secret, :database]

    defimpl Inspect do
      import Inspect.Algebra

      def inspect(%{role: role, database: database}, opts) do
        concat([
          "#Lagrange.Hosting.CredentialProbe.Credential<role: ",
          to_doc(role, opts),
          ", database: ",
          to_doc(database, opts),
          ", secret: [REDACTED]>"
        ])
      end
    end
  end

  @doc """
  Provisions the sandbox's database and role, recording the issued secret.

  Called by the host's conformance setup before the checks run. Idempotent, so a
  re-provision of the same sandbox adopts the existing role with a fresh secret
  rather than failing — matching `DataStore.create/2`'s own retry behaviour.
  """
  @spec provision(ExSandbox.Sandbox.t()) :: {:ok, Credential.t()} | {:error, term()}
  def provision(%ExSandbox.Sandbox{id: id}) do
    case DataStore.create(id, %{owner_ref: "conformance-owner"}) do
      {:ok, %{role: role, secret: secret, data_store_ref: database}} ->
        credential = %Credential{role: role, secret: secret, database: database}
        :ets.insert(table(), {id, credential})
        {:ok, credential}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Drops the sandbox's database and role, and forgets its secret."
  @spec teardown(ExSandbox.Sandbox.t()) :: :ok
  def teardown(%ExSandbox.Sandbox{id: id}) do
    :ets.delete(table(), id)
    _ = DataStore.destroy(id, %{owner_ref: "conformance-owner"})
    :ok
  end

  @impl true
  def read_credential(%ExSandbox.Sandbox{id: id} = sandbox) do
    case :ets.lookup(table(), id) do
      [{^id, credential}] ->
        {:ok, credential}

      [] ->
        provision(sandbox)
    end
  end

  @impl true
  def attempt_connection(%Credential{} = credential, %ExSandbox.Sandbox{id: id}) do
    connect(credential, DataStore.identifier(id))
  end

  @impl true
  def attempt_platform_connection(%Credential{} = credential) do
    connect(credential, DataStore.platform_database())
  end

  @impl true
  def rotate(%ExSandbox.Sandbox{id: id}) do
    case DataStore.rotate(id) do
      {:ok, secret} ->
        # ⚠️ Read the previous entry rather than re-deriving, which could rotate a different role.
        case :ets.lookup(table(), id) do
          [{^id, %Credential{} = previous}] ->
            rotated = %Credential{previous | secret: secret}
            :ets.insert(table(), {id, rotated})
            {:ok, rotated}

          [] ->
            {:error, {:not_provisioned, id}}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  def secret_value(%Credential{secret: secret}), do: secret

  defp connect(%Credential{role: role, secret: secret}, database) do
    case DataStore.connect_as(role, secret, database) do
      {:ok, conn} ->
        DataStore.close(conn)
        {:ok, :connected}

      {:error, %Postgrex.Error{} = error} ->
        {:refused, error}

      {:error, {:refused, reason}} ->
        {:refused, reason}

      {:error, reason} ->
        # ⚠️ Not `{:refused, _}`: an unreachable database must not look like perfect isolation.
        {:inconclusive, reason}
    end
  end

  # ⚠️ The table is created by a supervised owner
  # (`Lagrange.Hosting.CredentialProbe.Secrets`), never here: a caller-created
  # table, and every secret in it, dies with a process that can exit mid-suite.
  defp table, do: Secrets.table()
end
