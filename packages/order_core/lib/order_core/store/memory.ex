defmodule OrderCore.Store.Memory do
  @moduledoc """
  A store in memory: an ETS table and a lock server. Writes go to the
  table at once and are undone when the transaction answers an error.
  """

  use GenServer

  @behaviour OrderCore.Store

  alias OrderCore.Store

  @spec start() :: Store.t()
  def start do
    {:ok, pid} = GenServer.start(__MODULE__, nil)
    table = GenServer.call(pid, :table)
    %Store{module: __MODULE__, ref: %{locks: pid, table: table}}
  end

  @impl Store
  def transaction(ref, fun) do
    case Process.get({__MODULE__, :undo}) do
      nil -> outer(ref, fun)
      _undo -> fun.(%Store{module: __MODULE__, ref: ref})
    end
  end

  defp outer(%{locks: locks} = ref, fun) do
    Process.put({__MODULE__, :undo}, [])

    try do
      case fun.(%Store{module: __MODULE__, ref: ref}) do
        {:ok, _value} = ok ->
          ok

        {:error, _reason} = error ->
          undo(ref)
          error
      end
    rescue
      error ->
        undo(ref)
        reraise error, __STACKTRACE__
    after
      Process.delete({__MODULE__, :undo})
      GenServer.call(locks, :release)
    end
  end

  defp undo(%{table: table}) do
    for {key, old} <- Process.get({__MODULE__, :undo}, []) do
      if old == nil, do: :ets.delete(table, key), else: :ets.insert(table, {key, old})
    end
  end

  @impl Store
  def lock(%Store{ref: %{locks: locks}}, key), do: GenServer.call(locks, {:lock, key}, :infinity)

  @impl Store
  def get(%Store{ref: %{table: table}}, key) do
    case :ets.lookup(table, key) do
      [{^key, value}] -> value
      [] -> nil
    end
  end

  @impl Store
  def put(%Store{ref: %{table: table}} = tx, key, value) do
    Process.put({__MODULE__, :undo}, [{key, get(tx, key)} | Process.get({__MODULE__, :undo})])
    if value == nil, do: :ets.delete(table, key), else: :ets.insert(table, {key, value})
    :ok
  end

  @impl Store
  def list(%Store{ref: %{table: table}}, kind),
    do: :ets.match_object(table, {{kind, :_}, :_})

  @impl GenServer
  def init(nil) do
    table = :ets.new(__MODULE__, [:set, :public, read_concurrency: true])
    {:ok, %{table: table, held: %{}, waiting: %{}, owned: %{}}}
  end

  @impl GenServer
  def handle_call(:table, _from, state), do: {:reply, state.table, state}

  def handle_call({:lock, key}, {pid, _tag} = from, state) do
    case state.held do
      %{^key => ^pid} ->
        {:reply, :ok, state}

      %{^key => _other} ->
        waiting = Map.update(state.waiting, key, :queue.from_list([from]), &:queue.in(from, &1))
        {:noreply, %{state | waiting: waiting}}

      _free ->
        {:reply, :ok, grant(state, key, pid)}
    end
  end

  def handle_call(:release, {pid, _tag}, state), do: {:reply, :ok, release(state, pid)}

  @impl GenServer
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state),
    do: {:noreply, release(state, pid)}

  defp grant(state, key, pid) do
    unless Map.has_key?(state.owned, pid), do: Process.monitor(pid)

    %{
      state
      | held: Map.put(state.held, key, pid),
        owned: Map.update(state.owned, pid, [key], &[key | &1])
    }
  end

  defp release(state, pid) do
    {keys, owned} = Map.pop(state.owned, pid, [])
    state = %{state | owned: owned}
    Enum.reduce(keys, state, &pass/2)
  end

  defp pass(key, state) do
    queue = Map.get(state.waiting, key, :queue.new())

    case :queue.out(queue) do
      {{:value, {pid, _tag} = from}, rest} ->
        GenServer.reply(from, :ok)

        state = %{
          state
          | waiting: Map.put(state.waiting, key, rest),
            held: Map.delete(state.held, key)
        }

        grant(state, key, pid)

      {:empty, _queue} ->
        %{state | held: Map.delete(state.held, key), waiting: Map.delete(state.waiting, key)}
    end
  end
end
