defmodule Lagrange.Hosting.StartGate do
  @moduledoc """
  Bounds the sandbox and application starts this node runs at once, and holds
  them back while the host's available memory is under the floor
  (`sandbox/FR-313`). A start over the bound waits for a slot, the lowest
  priority number first and an application start before a sandbox start of
  the same priority, and after 15 s of waiting answers
  `{:snooze, seconds}` so its job stays queued. Each start held back emits
  `[:lagrange, :hosting, :start_gate, :queued]` and logs a line. A node not
  running the gate starts at once.

  Started with `:limit` and `:memory_floor_mb` over
  `Lagrange.Hosting.Config.start_gate/0`, `:available_mb`, a function answering
  the host's available memory in MB or `nil`, and `:wait_ms`.
  """
  use GenServer

  require Logger

  alias Lagrange.Hosting.Config

  @wait_ms 15_000
  @snooze_seconds 5
  @kinds %{application: 0, sandbox: 1}

  @type kind :: :application | :sandbox

  @doc false
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc """
  Runs `fun` once a slot is free and answers its result, or answers
  `{:snooze, seconds}` when none freed in time or memory is short.
  """
  @spec run(non_neg_integer(), kind(), (-> result)) :: result | {:snooze, pos_integer()}
        when result: term()
  def run(priority, kind, fun) when is_map_key(@kinds, kind) do
    case acquire(priority, kind) do
      :ok ->
        Process.put(__MODULE__, true)

        try do
          fun.()
        after
          Process.delete(__MODULE__)
          GenServer.cast(__MODULE__, {:release, self()})
        end

      :closed ->
        fun.()

      :busy ->
        {:snooze, @snooze_seconds}
    end
  end

  # A start inside another one this process holds runs in the outer slot.
  defp acquire(priority, kind) do
    case {Process.get(__MODULE__), GenServer.whereis(__MODULE__)} do
      {true, _gate} -> :closed
      {_none, nil} -> :closed
      {_none, gate} -> GenServer.call(gate, {:acquire, priority, kind}, :infinity)
    end
  end

  @impl GenServer
  def init(opts) do
    config = Config.start_gate()

    {:ok,
     %{
       limit: Keyword.get(opts, :limit, config.limit),
       floor_mb: Keyword.get(opts, :memory_floor_mb, config.memory_floor_mb),
       available_mb: Keyword.get(opts, :available_mb, &available_mb/0),
       wait_ms: Keyword.get(opts, :wait_ms, @wait_ms),
       held: %{},
       waiting: [],
       seq: 0
     }}
  end

  @impl GenServer
  def handle_call({:acquire, priority, kind}, {pid, _tag} = from, state) do
    rank = {priority, @kinds[kind], state.seq}
    state = %{state | seq: state.seq + 1}

    cond do
      short_mb = memory_short(state) ->
        queued(state, priority, kind, :memory, short_mb)
        {:reply, :busy, state}

      map_size(state.held) < state.limit and state.waiting == [] ->
        {:reply, :ok, hold(state, pid, Process.monitor(pid))}

      true ->
        queued(state, priority, kind, :slots, nil)
        Process.send_after(self(), {:expire, rank}, state.wait_ms)
        waiter = %{rank: rank, from: from, pid: pid, monitor: Process.monitor(pid)}
        {:noreply, %{state | waiting: Enum.sort_by([waiter | state.waiting], & &1.rank)}}
    end
  end

  @impl GenServer
  def handle_cast({:release, pid}, state), do: {:noreply, state |> release(pid) |> grant()}

  @impl GenServer
  def handle_info({:expire, rank}, state) do
    case Enum.split_with(state.waiting, &(&1.rank == rank)) do
      {[waiter], rest} ->
        Process.demonitor(waiter.monitor, [:flush])
        GenServer.reply(waiter.from, :busy)
        {:noreply, %{state | waiting: rest}}

      {[], _waiting} ->
        {:noreply, state}
    end
  end

  def handle_info({:DOWN, _monitor, :process, pid, _reason}, state) do
    waiting = Enum.reject(state.waiting, &(&1.pid == pid))
    {:noreply, %{state | waiting: waiting} |> release(pid) |> grant()}
  end

  defp hold(state, pid, monitor), do: %{state | held: Map.put(state.held, pid, monitor)}

  defp release(state, pid) do
    case Map.pop(state.held, pid) do
      {nil, _held} ->
        state

      {monitor, held} ->
        Process.demonitor(monitor, [:flush])
        %{state | held: held}
    end
  end

  defp grant(%{waiting: [next | rest]} = state) do
    if map_size(state.held) < state.limit and is_nil(memory_short(state)) do
      GenServer.reply(next.from, :ok)
      grant(%{hold(state, next.pid, next.monitor) | waiting: rest})
    else
      state
    end
  end

  defp grant(state), do: state

  defp memory_short(%{floor_mb: floor_mb} = state) when is_integer(floor_mb) do
    case state.available_mb.() do
      available when is_integer(available) and available < floor_mb -> available
      _enough_or_unknown -> nil
    end
  end

  defp memory_short(_state), do: nil

  defp queued(state, priority, kind, reason, available_mb) do
    starting = map_size(state.held)
    waiting = length(state.waiting) + if(reason == :slots, do: 1, else: 0)

    :telemetry.execute(
      [:lagrange, :hosting, :start_gate, :queued],
      %{starting: starting, waiting: waiting},
      %{priority: priority, kind: kind, reason: reason, limit: state.limit}
    )

    Logger.info(
      case reason do
        :slots ->
          "start gate: #{kind} start at priority #{priority} queued, " <>
            "#{starting}/#{state.limit} starting, #{waiting} waiting"

        :memory ->
          "start gate: #{kind} start at priority #{priority} held back, " <>
            "#{available_mb} MB available under the #{state.floor_mb} MB floor"
      end
    )
  end

  defp available_mb do
    with {:ok, text} <- File.read("/proc/meminfo"),
         [_line, kb] <- Regex.run(~r/^MemAvailable:\s+(\d+) kB/m, text) do
      div(String.to_integer(kb), 1024)
    else
      _no_reading -> nil
    end
  end
end
