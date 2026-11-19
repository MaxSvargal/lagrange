defmodule Lagrange.Hosting.StartGate do
  @moduledoc """
  Bounds the sandbox and application starts this node runs at once, and holds
  them back while the host's available memory is under the floor
  (`sandbox/FR-313`). A start over the bound waits for a slot, the lowest
  priority number first and an application start before a sandbox start of
  the same priority; a job's priority number falls by one for each minute
  since it was queued. After 15 s of waiting a start answers
  `{:snooze, seconds}` so its job stays queued. A job queued 5 minutes ago or
  more starts through the memory floor rather than wait longer. A start
  inside one that holds a slot, in its process or one it spawned, runs in
  that slot. A node not running the gate starts at once.

  Each start held back emits `[:lagrange, :hosting, :start_gate, :queued]`,
  and one that starts through the floor
  `[:lagrange, :hosting, :start_gate, :floor_passed]`. A line is logged when
  starts begin to queue or memory falls under the floor.

  `config :lagrange_hosting, Lagrange.Hosting.StartGate` holds `limit:`, the
  starts at once (3), and `memory_floor_mb:` (none). Started with those keys,
  `:available_mb`, a function answering the host's available memory in MB or
  `nil`, and `:wait_ms`, each over the configuration.
  """
  use GenServer

  require Logger

  @wait_ms 15_000
  @snooze_seconds 5
  @limit 3
  @promote_ms 60_000
  @floor_pass_ms 300_000
  @kinds %{application: 0, sandbox: 1}

  @type kind :: :application | :sandbox
  @type job :: %{priority: non_neg_integer(), inserted_at: DateTime.t() | nil}

  @doc false
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc """
  Runs `fun` for `job` once a slot is free and answers its result, or answers
  `{:snooze, seconds}` when none freed in time or memory is short.
  """
  @spec run(job(), kind(), (-> result)) :: result | {:snooze, pos_integer()}
        when result: term()
  def run(%{priority: priority, inserted_at: since}, kind, fun) when is_map_key(@kinds, kind) do
    case acquire(priority, kind, since) do
      :ok ->
        try do
          fun.()
        after
          GenServer.cast(__MODULE__, {:release, self()})
        end

      :inside ->
        fun.()

      :absent ->
        Logger.info(
          "start gate: not running; #{kind} start at priority #{priority} runs unguarded"
        )

        fun.()

      :busy ->
        {:snooze, @snooze_seconds}
    end
  end

  defp acquire(priority, kind, since) do
    case GenServer.whereis(__MODULE__) do
      nil ->
        :absent

      gate ->
        callers = Lagrange.Owner.chain()
        GenServer.call(gate, {:acquire, priority, kind, since, callers}, :infinity)
    end
  end

  @impl GenServer
  def init(opts) do
    settings = Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
    pick = fn key, default -> Keyword.get(opts, key) || Keyword.get(settings, key) || default end

    state = %{
      limit: pick.(:limit, @limit),
      floor_mb: pick.(:memory_floor_mb, nil),
      available_mb: pick.(:available_mb, &available_mb/0),
      wait_ms: pick.(:wait_ms, @wait_ms),
      held: %{},
      waiting: [],
      seq: 0,
      short?: false
    }

    Logger.info(
      "start gate: counting from no starts held, limit #{state.limit}, " <>
        "memory floor #{state.floor_mb || "none"}"
    )

    if state.floor_mb && is_nil(state.available_mb.()) do
      Logger.warning(
        "start gate: memory floor #{state.floor_mb} MB is set, " <>
          "but available memory cannot be read; the floor holds nothing back"
      )
    end

    {:ok, state}
  end

  @impl GenServer
  def handle_call({:acquire, priority, kind, since, callers}, {pid, _tag} = from, state) do
    short_mb = memory_short(state)

    cond do
      Enum.any?(callers, &Map.has_key?(state.held, &1)) ->
        {:reply, :inside, state}

      short_mb && not aged?(since) ->
        {:reply, :busy, held_back(state, priority, kind, short_mb)}

      true ->
        ref = make_ref()

        waiter = %{
          ref: ref,
          seq: state.seq,
          priority: priority,
          kind: kind,
          since: since,
          from: from,
          pid: pid,
          monitor: Process.monitor(pid)
        }

        first? = state.waiting == []
        state = grant(%{state | seq: state.seq + 1, waiting: [waiter | state.waiting]})

        if Enum.any?(state.waiting, &(&1.ref == ref)) do
          queued(state, priority, kind, first?)
          Process.send_after(self(), {:expire, ref}, state.wait_ms)
        end

        {:noreply, state}
    end
  end

  @impl GenServer
  def handle_cast({:release, pid}, state), do: {:noreply, state |> release(pid) |> grant()}

  @impl GenServer
  def handle_info({:expire, ref}, state) do
    state = grant(state)

    case Enum.split_with(state.waiting, &(&1.ref == ref)) do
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

  defp release(state, pid) do
    case Map.pop(state.held, pid) do
      {nil, _held} ->
        state

      {monitor, held} ->
        Process.demonitor(monitor, [:flush])
        %{state | held: held}
    end
  end

  defp grant(state) when map_size(state.held) >= state.limit, do: state

  defp grant(state) do
    short_mb = memory_short(state)
    now = DateTime.utc_now()

    state.waiting
    |> Enum.filter(&(is_nil(short_mb) or aged?(&1.since, now)))
    |> Enum.min_by(&rank(&1, now), fn -> nil end)
    |> case do
      nil ->
        state

      next ->
        if short_mb, do: floor_passed(state, next.priority, next.kind, next.since, short_mb)
        GenServer.reply(next.from, :ok)

        grant(%{
          state
          | held: Map.put(state.held, next.pid, next.monitor),
            waiting: Enum.reject(state.waiting, &(&1.ref == next.ref))
        })
    end
  end

  defp rank(waiter, now) do
    promoted = max(waiter.priority - div(age_ms(waiter.since, now), @promote_ms), 0)
    {promoted, @kinds[waiter.kind], waiter.seq}
  end

  defp aged?(since, now \\ DateTime.utc_now()), do: age_ms(since, now) >= @floor_pass_ms

  defp age_ms(nil, _now), do: 0
  defp age_ms(since, now), do: max(DateTime.diff(now, since, :millisecond), 0)

  defp memory_short(%{floor_mb: floor_mb} = state) when is_integer(floor_mb) do
    case state.available_mb.() do
      available when is_integer(available) and available < floor_mb -> available
      _enough_or_unknown -> nil
    end
  end

  defp memory_short(_state), do: nil

  defp queued(state, priority, kind, first?) do
    starting = map_size(state.held)
    waiting = length(state.waiting)
    emit(:queued, %{starting: starting, waiting: waiting}, priority, kind, :slots, state)

    if first? do
      Logger.info(
        "start gate: #{kind} start at priority #{priority} queued, " <>
          "#{starting}/#{state.limit} starting, #{waiting} waiting"
      )
    end
  end

  defp held_back(state, priority, kind, available_mb) do
    starting = map_size(state.held)

    emit(
      :queued,
      %{starting: starting, waiting: length(state.waiting)},
      priority,
      kind,
      :memory,
      state
    )

    unless state.short? do
      Logger.info(
        "start gate: #{kind} start at priority #{priority} held back, " <>
          "#{available_mb} MB available under the #{state.floor_mb} MB floor"
      )
    end

    %{state | short?: true}
  end

  defp floor_passed(state, priority, kind, since, available_mb) do
    waited_s = div(age_ms(since, DateTime.utc_now()), 1000)

    emit(
      :floor_passed,
      %{available_mb: available_mb, waited_s: waited_s},
      priority,
      kind,
      :memory,
      state
    )

    Logger.warning(
      "start gate: #{kind} start at priority #{priority} starts after #{waited_s} s queued, " <>
        "#{available_mb} MB available under the #{state.floor_mb} MB floor"
    )
  end

  defp emit(event, measurements, priority, kind, reason, state) do
    :telemetry.execute(
      [:lagrange, :hosting, :start_gate, event],
      measurements,
      %{priority: priority, kind: kind, reason: reason, limit: state.limit}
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
