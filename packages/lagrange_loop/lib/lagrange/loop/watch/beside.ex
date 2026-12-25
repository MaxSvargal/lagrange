defmodule Lagrange.Loop.Watch.Beside do
  @moduledoc """
  The lanes of the watch's tick (`coding-loop/FR-10324`): each heavy pass runs in a
  process of its own that lives as long as the watch, one run at a time, so the
  start step never waits on it. A lane keeps its last answer; a run past the
  deadline is ended, named by `report/1` and started again by the next tick.
  A pass that exits with `{:shutdown, _}` ends the watch: its owner receives
  `{:beside, :exit, reason}`. A lane's first answer sends `{:beside, :first, lane}`.
  """
  @moduledoc tier: :internal

  use GenServer

  @deadline_ms 30 * 60_000

  @type report :: %{
          lane: String.t(),
          value: term(),
          ms: non_neg_integer(),
          fault: String.t() | nil
        }

  @doc "Starts the lanes of the calling process; `:deadline` in ms, default 30 minutes."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, %{
      owner: self(),
      callers: [self() | Process.get(:"$callers", [])],
      deadline: opts[:deadline] || @deadline_ms,
      lanes: %{}
    })
  end

  @doc "Runs `fun` in `lane`, unless its last run still goes on."
  @spec run(pid(), String.t(), (-> term())) :: :started | :running
  def run(pid, lane, fun), do: GenServer.call(pid, {:run, lane, fun}, :infinity)

  @doc "Waits until `lane` is idle, at most `ms`."
  @spec await(pid(), String.t(), non_neg_integer()) :: :idle | :running
  def await(pid, lane, ms), do: GenServer.call(pid, {:await, lane, ms}, :infinity)

  @doc "The last answer of `lane`, `nil` before the first."
  @spec last(pid(), String.t()) :: term()
  def last(pid, lane), do: GenServer.call(pid, {:last, lane}, :infinity)

  @doc "The last ended run of each lane, by lane; `fault` names a run that gave no answer."
  @spec report(pid()) :: [report()]
  def report(pid), do: GenServer.call(pid, :report, :infinity)

  @doc "Waits at most `ms` for the running lanes, then ends them all."
  @spec stop(pid(), non_neg_integer()) :: :ok
  def stop(pid, ms) do
    until = System.monotonic_time(:millisecond) + ms

    for %{lane: lane} <- GenServer.call(pid, :lanes, :infinity),
        do: await(pid, lane, max(until - System.monotonic_time(:millisecond), 0))

    GenServer.stop(pid)
  end

  @impl true
  def init(state) do
    Process.flag(:trap_exit, true)
    {:ok, state}
  end

  @impl true
  def handle_call({:run, name, fun}, _from, state) do
    lane =
      state.lanes[name] || %{pid: nil, run: nil, value: nil, ms: nil, fault: nil, waiting: []}

    if lane.run do
      {:reply, :running, state}
    else
      pid = lane.pid || worker(state.callers)
      run = make_ref()
      send(pid, {:run, self(), name, run, fun})
      Process.send_after(self(), {:overdue, name, run}, state.deadline)
      {:reply, :started, put(state, name, %{lane | pid: pid, run: {run, now()}})}
    end
  end

  def handle_call({:await, name, ms}, from, state) do
    case state.lanes[name] do
      %{run: {_, _}} = lane ->
        Process.send_after(self(), {:waited, name, from}, ms)
        {:noreply, put(state, name, %{lane | waiting: [from | lane.waiting]})}

      _ ->
        {:reply, :idle, state}
    end
  end

  def handle_call({:last, name}, _from, state),
    do: {:reply, get_in(state.lanes, [name, :value]), state}

  def handle_call(:lanes, _from, state),
    do: {:reply, for({name, _} <- state.lanes, do: %{lane: name}), state}

  def handle_call(:report, _from, state) do
    ended =
      for {name, %{ms: ms} = lane} <- Enum.sort(state.lanes),
          ms != nil,
          do: %{lane: name, value: lane.value, ms: ms, fault: lane.fault}

    {:reply, ended, state}
  end

  @impl true
  def handle_info({:done, name, run, result}, state) do
    case {state.lanes[name], result} do
      {%{run: {^run, _}}, {:exit, reason}} ->
        send(state.owner, {:beside, :exit, reason})
        {:noreply, state}

      {%{run: {^run, _}} = lane, {:ok, value}} ->
        if lane.value == nil, do: send(state.owner, {:beside, :first, name})
        {:noreply, ended(state, name, %{lane | value: value, fault: nil})}

      _ ->
        {:noreply, state}
    end
  end

  def handle_info({:overdue, name, run}, state) do
    case state.lanes[name] do
      %{run: {^run, _}} = lane ->
        Process.exit(lane.pid, :kill)

        fault =
          "it ran past #{div(state.deadline, 1000)} s and was ended; the next tick runs it again"

        {:noreply, ended(state, name, %{lane | pid: nil, fault: fault})}

      _ ->
        {:noreply, state}
    end
  end

  def handle_info({:waited, name, from}, state) do
    lane = state.lanes[name]
    if from in lane.waiting, do: GenServer.reply(from, :running)
    {:noreply, put(state, name, %{lane | waiting: List.delete(lane.waiting, from)})}
  end

  def handle_info({:EXIT, pid, reason}, state) do
    case Enum.find(state.lanes, fn {_, lane} -> lane.pid == pid end) do
      {name, lane} ->
        fault = "its process ended: #{Exception.format_exit(reason)}"
        {:noreply, ended(state, name, %{lane | pid: nil, fault: fault})}

      nil ->
        {:noreply, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    for {_, %{pid: pid}} <- state.lanes, pid, do: Process.exit(pid, :kill)
  end

  defp ended(state, name, %{run: run} = lane) do
    for from <- lane.waiting, do: GenServer.reply(from, :idle)
    ms = if run, do: now() - elem(run, 1), else: lane.ms || 0
    put(state, name, %{lane | run: nil, waiting: [], ms: ms})
  end

  defp put(state, name, lane), do: put_in(state.lanes[name], lane)

  defp worker(callers) do
    spawn_link(fn ->
      Process.put(:"$callers", callers)
      work()
    end)
  end

  defp work do
    receive do
      {:run, server, name, run, fun} -> send(server, {:done, name, run, answer(fun)})
    end

    work()
  end

  defp answer(fun) do
    {:ok, fun.()}
  catch
    :exit, {:shutdown, _} = reason -> {:exit, reason}
  end

  defp now, do: System.monotonic_time(:millisecond)
end
