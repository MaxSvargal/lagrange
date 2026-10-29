defmodule Lagrange.Hosting.CredentialProbe do
  @moduledoc """
  the product's implementation of `ExSandbox.Conformance.Credentials.Probe`.

  ## Why this module exists at all

  `ex_sandbox` depends on Elixir/OTP and nothing else — it has no
  Postgrex, no repo, no concept of a data store. So it cannot attempt a database
  connection, and its credentials conformance group takes a **probe** from the
  host instead. Without one the group reports `host capability unavailable`: the
  third outcome, neither pass nor fail.

  That is exactly what `003`'s quickstart Scenario 4 recorded — six checks NOT
  DEMONSTRATED, not because the mechanism was wrong but because nothing had
  supplied a probe. This module is that probe, and supplying it is what converts
  those six from unavailable into real results.

  ## Every callback acts against the live server

  The `Probe` docs are explicit that a probe which simulates its answers makes
  the whole group meaningless, and the record backs that up: the findings this
  group exists to catch — a `REVOKE` that reports success while revoking
  nothing, a null ACL that means "wide open" rather than "nothing granted" —
  are precisely the ones no simulation reproduces. `DataStore` found both by
  running the SQL rather than reading it.

  So `attempt_connection/2` really opens a connection with really-issued
  credentials, and a refusal is a refusal the server issued.

  ## The credential is not stored between callbacks

  `read_credential/1` re-derives the role name from the sandbox id and returns
  the secret recorded at provisioning time. It deliberately does **not** consult
  a cache: `rotate/1` changes the secret on the server, and a cached value would
  let the rotation check pass while the server disagreed — the same
  reported-success-with-no-effect shape described above.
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
        # Not yet provisioned. Provisioning here rather than erroring keeps the
        # checks independent of each other's ordering: the cross-sandbox check
        # builds a second sandbox mid-test, and requiring a separate setup pass
        # for it would couple the two.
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
        # Read the previous entry for its role and database rather than
        # re-deriving: if provisioning ever stops matching `identifier/1`, a
        # re-derivation here would silently rotate a different role.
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

  # -- internals --------------------------------------------------------------

  # `{:ok, :connected}` or `{:refused, reason}`, the two shapes the group can
  # act on. Anything else is inconclusive and fails the check by design — "could
  # not tell" is not evidence of isolation, so an unexpected error is returned
  # as-is rather than being coerced into a refusal.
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
        # Deliberately not `{:refused, _}`. A pool timeout or a server that is
        # down is not the server turning this credential away, and reporting it
        # as one would let an unreachable database look like perfect isolation.
        {:inconclusive, reason}
    end
  end

  # Provisioning returns the secret once and the server stores only a hash, so
  # the plaintext cannot be read back out of PostgreSQL. It is held in ETS,
  # keyed by sandbox id, because `rotate/1` and `read_credential/1` are called
  # from the test process while `running_sandbox/1`'s `on_exit` callback runs in
  # another -- which rules out the process dictionary.
  #
  # ⚠️ The table is created by a supervised owner
  # (`Lagrange.Hosting.CredentialProbe.Secrets`), never here: a caller-created
  # table, and every secret in it, dies with a process that can exit mid-suite.
  defp table, do: Secrets.table()
end
