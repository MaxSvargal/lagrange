defmodule Lagrange.Hosting.CredentialProbe.Secrets do
  @moduledoc """
  Owns the ETS table `Lagrange.Hosting.CredentialProbe` records issued secrets in.

  ## Why a process exists for a table

  ⚠️ An ETS table dies with the process that created it, so this one is not
  created by **whoever touches it first**.

  Letting the first caller create it has two defects, and the first matters most:

    * **The owner is arbitrary and short-lived.** Whichever process arrived
      first — an ExUnit test process, a request process — owns the table, and
      every recorded secret disappears when it exits. Provisioning and teardown
      run in different processes on purpose (`running_sandbox/1`'s `on_exit`
      callback is not the test process), so the caller that creates the table is
      routinely not the caller that outlives it. A sandbox whose secret is gone
      cannot be reached, rotated, or checked.
    * **Two first callers race.** Both see `:undefined`, both call `:ets.new/2`
      with the same `:named_table` name, and the loser raises
      `** (ArgumentError) … table name already exists`. Rescuing that papers
      over the raise while leaving the ownership defect exactly where it is.

  Supervised, the table is created once, by a process that outlives every
  caller, before any of them run. There is no first caller and nothing to race,
  so there is nothing left to rescue.

  ⚠️ `:public` on purpose: this process owns the table's *lifetime*, not its
  contents, so callers write directly rather than through a `GenServer.call`.

  The probe's reads and writes are single ETS operations; routing them through
  this process would slow every `read_credential/1` for no invariant it could
  enforce.
  """

  use GenServer

  # The same atom names the process and the table. They live in different
  # namespaces, and giving them one name means a reader who finds either one
  # finds the other.
  @table __MODULE__

  @doc """
  The table, for `Lagrange.Hosting.CredentialProbe` to read and write directly.

  Raises when the `:lagrange_hosting` application is not running, because the honest
  alternative — creating the table here — is the defect this module exists to
  remove, and the dishonest one is a probe that reports a sandbox unprovisioned
  because it has forgotten the secret it issued.
  """
  @spec table() :: :ets.table()
  def table do
    case :ets.whereis(@table) do
      :undefined ->
        raise "#{inspect(@table)} does not exist; the :lagrange_hosting application is not running"

      tid ->
        tid
    end
  end

  @doc false
  def start_link(opts) do
    GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, __MODULE__))
  end

  @impl true
  def init(:ok) do
    # `read_concurrency` is irrelevant at this scale and omitted.
    :ets.new(@table, [:named_table, :public, :set])
    {:ok, :ok}
  end
end
