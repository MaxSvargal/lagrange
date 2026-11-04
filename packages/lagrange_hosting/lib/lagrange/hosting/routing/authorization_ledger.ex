defmodule Lagrange.Hosting.Routing.AuthorizationLedger do
  @moduledoc """
  Aggregates authorization decisions in memory and flushes them on a window.

  Rows aggregate on every recorded fact except the timestamp --
  `{hostname, decision, reason, tenant_id, environment_id, window}` --
  with `occurred_at` as the window's start and `count` as how many
  decisions fell in it. This keeps a flood of handshakes against unseen
  domains from writing one row each; retention
  (`Lagrange.Hosting.Routing.AuthorizationRecord`'s scheduled `:prune`) bounds only
  how long a flood survives.

  A node crash loses the current (bounded) window; that is acceptable
  since this is observability, not billing.

  `record/1` writes straight through when the table is not running,
  since this record is the only diagnostic the `ask` endpoint produces.

  `flush/1` is a plain function, not a `GenServer.call`, so the periodic
  flush and a test's flush take the same path and write on the test's own
  sandboxed connection. The hostname-scoped form lets an `async: true`
  test flush without writing another test's pending decisions.
  """
  @moduledoc tier: :public
  use GenServer

  require Logger

  alias Lagrange.Hosting.Routing.AuthorizationRecord

  @table __MODULE__.Table
  @default_flush_window_ms :timer.seconds(30)

  @doc false
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc """
  Counts one decision toward its window, or writes it directly if this is not
  running. See the moduledoc on both halves.
  """
  @spec record(map()) :: :ok
  def record(attrs) when is_map(attrs) do
    if ready?() do
      count(attrs)
    else
      write([Map.put(attrs, :count, 1)])
    end
  end

  @doc """
  Writes the aggregated decisions out and forgets them.

  `:all` is what the window timer flushes. A hostname flushes only that
  hostname's decisions -- see the moduledoc on why a test needs that.
  """
  @spec flush(:all | String.t()) :: :ok
  def flush(scope \\ :all)

  def flush(scope) do
    if ready?(), do: write(take(scope)), else: :ok
  end

  @doc "Forgets everything pending, writing nothing. Test support."
  @spec reset() :: :ok
  def reset do
    if ready?(), do: :ets.delete_all_objects(@table)
    :ok
  end

  @doc "The window decisions are aggregated over, in milliseconds."
  @spec flush_window_ms() :: pos_integer()
  def flush_window_ms do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:flush_window_ms] ||
      @default_flush_window_ms
  end

  defp count(attrs) do
    key = key(attrs)
    _count = :ets.update_counter(@table, key, {2, 1}, {key, 0})
    :ok
  end

  defp key(attrs) do
    {attrs.hostname, attrs.decision, attrs.reason, attrs.tenant_id, attrs.environment_id,
     window_start(attrs.occurred_at)}
  end

  # The window a timestamp falls in, as its start. Floor division on the epoch
  # rather than a rolling window from the first decision: two nodes recording
  # the same refusal land in the same window, and a reader comparing two rows
  # is comparing two intervals of the same length at the same offsets.
  defp window_start(%DateTime{} = at) do
    window = flush_window_ms()
    ms = DateTime.to_unix(at, :millisecond)

    DateTime.from_unix!(div(ms, window) * window, :millisecond)
  end

  # ⚠️ `:ets.take/2` per key, not `tab2list` then `delete_all_objects`: the
  # handshake path writes during a flush, and the delete would drop its counts.
  defp take(scope) do
    @table
    |> :ets.select(keys(scope))
    |> Enum.flat_map(&:ets.take(@table, &1))
    |> Enum.map(&attrs/1)
  end

  defp keys(:all), do: [{{:"$1", :_}, [], [:"$1"]}]

  defp keys(hostname) when is_binary(hostname),
    do: [{{:"$1", :_}, [{:==, {:element, 1, :"$1"}, hostname}], [:"$1"]}]

  defp attrs({{hostname, decision, reason, tenant_id, environment_id, window_start}, count}) do
    %{
      hostname: hostname,
      decision: decision,
      reason: reason,
      tenant_id: tenant_id,
      environment_id: environment_id,
      occurred_at: window_start,
      count: count
    }
  end

  defp write([]), do: :ok

  # ⚠️ `bulk_create` raises when the connection itself fails. Uncaught, that kills
  # this process, which owns the table and the flush timer.
  defp write(rows) do
    Ash.bulk_create(rows, AuthorizationRecord, :record,
      authorize?: false,
      return_errors?: true,
      stop_on_error?: false
    )
    |> report()
  rescue
    error ->
      Logger.error("routing: could not flush authorization decisions: #{inspect(error)}")
  end

  defp report(%Ash.BulkResult{status: :success}), do: :ok

  # ⚠️ Logged and swallowed: a failed record must not change a decision
  # (`Lagrange.Hosting.Routing.Authorize`), and raising would stop the flush timer.
  defp report(%Ash.BulkResult{errors: errors}) do
    Logger.error("routing: could not flush authorization decisions: #{inspect(errors)}")
  end

  defp ready?, do: :ets.whereis(@table) != :undefined

  @impl true
  def init(_opts) do
    Process.flag(:trap_exit, true)

    :ets.new(@table, [
      :named_table,
      :public,
      :set,
      read_concurrency: true,
      write_concurrency: true
    ])

    {:ok, schedule(%{})}
  end

  @impl true
  def handle_info(:flush, state) do
    flush(:all)
    {:noreply, schedule(state)}
  end

  @impl true
  # Flush-on-terminate: an orderly shutdown does not have to lose its window.
  # A crash still does -- see the moduledoc.
  def terminate(_reason, _state) do
    flush(:all)
    :ok
  end

  # ⚠️ Off under `config/test.exs` only: there every connection is owned by a test
  # process, so a timer write here is an ownership error in an unrelated test.
  # Tests call `flush/1` themselves, on their own connection.
  defp schedule(state) do
    if periodic?(), do: Process.send_after(self(), :flush, flush_window_ms())
    state
  end

  defp periodic? do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
    |> Keyword.get(:periodic_flush?, true)
  end
end
