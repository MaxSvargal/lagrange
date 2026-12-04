defmodule Lagrange.Hosting.CredentialProbe.Secrets do
  @moduledoc """
  Owns the ETS table `Lagrange.Hosting.CredentialProbe` records issued secrets in.

  ⚠️ An ETS table dies with the process that created it, so this supervised process
  creates it once, before any caller runs.

  ⚠️ `:public` on purpose: this process owns the table's lifetime, not its contents,
  so callers write directly.
  """

  use GenServer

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
    :ets.new(@table, [:named_table, :public, :set])
    {:ok, :ok}
  end
end
