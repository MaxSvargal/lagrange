defmodule Lagrange.Engine.Tenants.ActiveCache do
  @moduledoc """
  `Lagrange.Engine.Tenants.active/0`, kept per node for `ttl_ms` (30 s) in an
  ETS table this process owns, for the `AshOban` tenant fan-out
  (`tenancy/FR-018`). A tenant suspended within the window gets one more
  scheduled job, which `Lagrange.Engine.Tenants.OnlyWhileActive` cancels.

  `config :lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, ttl_ms: 0` reads
  on every call; so does a node that does not start the table.
  """
  @moduledoc tier: :public
  use GenServer

  @table __MODULE__
  @ttl_ms 30_000

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil) do
    :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    {:ok, nil}
  end

  @doc """
  The active tenant ids, at most `ttl_ms` old. `opts`: `ttl_ms`, and `table`,
  an ETS table to keep them in instead of the node's, for a caller whose
  reads must not see another caller's, such as a test beside others.
  """
  @spec active(keyword()) :: [term()]
  def active(opts \\ []) do
    ttl = Keyword.get_lazy(opts, :ttl_ms, &ttl_ms/0)
    table = Keyword.get(opts, :table, @table)
    now = System.monotonic_time(:millisecond)

    case lookup(table) do
      {at, ids} when ttl > 0 and now - at < ttl -> ids
      _stale -> keep(table, now, Lagrange.Engine.Tenants.active())
    end
  end

  defp lookup(table) do
    case :ets.lookup(table, :active) do
      [{:active, at, ids}] -> {at, ids}
      [] -> nil
    end
  rescue
    ArgumentError -> nil
  end

  defp keep(table, now, ids) do
    :ets.insert(table, {:active, now, ids})
    ids
  rescue
    ArgumentError -> ids
  end

  defp ttl_ms,
    do:
      Application.get_env(:lagrange_engine, __MODULE__, [])
      |> Keyword.get(:ttl_ms, @ttl_ms)
end
