defmodule Gatehouse.StepCpu do
  @moduledoc """
  The CPU seconds a gate step used (`testing/FR-1388`): the OS processes
  under the ports its processes opened, each counted to its last reading,
  plus the BEAM's own CPU while it ran, shared among the running steps by
  their reductions. A step is the set of processes sharing its group leader;
  a step that opened OS ports none of which was read is unmeasured.
  """
  @moduledoc tier: :internal

  use GenServer

  alias Gatehouse.Tests.Watch

  @sample_ms 500

  @doc "Starts counting the calling process's group; `stop/0` from the same group answers."
  def start do
    pid =
      case GenServer.start(__MODULE__, nil, name: __MODULE__) do
        {:ok, pid} -> pid
        {:error, {:already_started, pid}} -> pid
      end

    GenServer.call(pid, {:start, self(), Process.group_leader()})
  catch
    :exit, _ -> :error
  end

  @doc "The CPU seconds the calling group used since `start/0`, or nil when unmeasured."
  def stop do
    GenServer.call(__MODULE__, {:stop, Process.group_leader()}, 30_000)
  catch
    :exit, _ -> nil
  end

  @impl true
  def init(nil) do
    if user = Process.whereis(:user), do: Process.group_leader(self(), user)

    traced =
      try do
        :erlang.trace(:new_ports, true, [:ports, {:tracer, self()}])
        true
      rescue
        _ -> false
      end

    {:ok,
     %{
       steps: %{},
       live: %{},
       runtime: runtime(),
       timer: nil,
       reading: false,
       waiting: [],
       traced: traced
     }}
  end

  @impl true
  def handle_call({:start, owner, leader}, _from, state) do
    # ⚠️ The BEAM's CPU before this step started is the running steps' or nobody's: settle
    # it first, so the new step's first share starts now.
    state = beam(state)

    step = %{
      ref: Process.monitor(owner),
      ports: MapSet.new(),
      read: MapSet.new(),
      os: %{},
      reds: %{},
      beam_ms: 0,
      ok: state.traced
    }

    {:reply, :ok, schedule(%{state | steps: Map.put(state.steps, leader, step)})}
  end

  def handle_call({:stop, leader}, from, state) do
    state = beam(state)
    live? = Enum.any?(state.live, fn {_port, owner} -> owner == leader end)

    cond do
      state.reading ->
        {:noreply, %{state | waiting: [{from, leader} | state.waiting]}}

      live? ->
        {:noreply, %{read(state) | waiting: [{from, leader} | state.waiting]}}

      true ->
        {seconds, state} = finish(state, leader)
        {:reply, seconds, state}
    end
  end

  @impl true
  def handle_info({:trace, port, :open, opener, name}, state),
    do: {:noreply, opened(state, port, opener, name)}

  def handle_info({:trace, port, :closed, _reason}, state),
    do: {:noreply, %{state | live: Map.delete(state.live, port)}}

  def handle_info({:trace, _port, _event, _detail}, state), do: {:noreply, state}

  def handle_info(:tick, state) do
    state = beam(%{state | timer: nil})
    state = if state.live != %{} and not state.reading, do: read(state), else: state
    {:noreply, schedule(state)}
  end

  def handle_info({:read, roots, table}, state) do
    state = %{state | steps: readings(state.steps, roots, table), reading: false}

    {answers, state} =
      Enum.map_reduce(state.waiting, %{state | waiting: []}, fn {from, leader}, acc ->
        {seconds, acc} = finish(acc, leader)
        {{from, seconds}, acc}
      end)

    for {from, seconds} <- answers, do: GenServer.reply(from, seconds)
    {:noreply, state}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    gone = for {leader, step} <- state.steps, step.ref == ref, do: leader
    live = for {_port, leader} = entry <- state.live, leader not in gone, into: %{}, do: entry
    {:noreply, %{state | steps: Map.drop(state.steps, gone), live: live}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp opened(state, port, opener, name) do
    with {:group_leader, leader} <- Process.info(opener, :group_leader),
         %{} = step <- state.steps[leader],
         true <-
           match?({:os_pid, pid} when is_integer(pid), Port.info(port, :os_pid)) or
             String.contains?(to_string(name), "/") do
      step = %{step | ports: MapSet.put(step.ports, port)}

      %{
        state
        | steps: Map.put(state.steps, leader, step),
          live: Map.put(state.live, port, leader)
      }
    else
      _ -> state
    end
  end

  defp os_pid(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} when is_integer(pid) and pid > 0 -> pid
      _ -> nil
    end
  end

  defp finish(state, leader) do
    case Map.pop(state.steps, leader) do
      {nil, _steps} ->
        {nil, state}

      {step, steps} ->
        Process.demonitor(step.ref, [:flush])
        {seconds(step), %{state | steps: steps}}
    end
  end

  defp seconds(%{ok: false}), do: nil

  defp seconds(step) do
    if MapSet.size(step.ports) > 0 and MapSet.size(step.read) == 0,
      do: nil,
      else: Float.round((Enum.sum(Map.values(step.os)) + step.beam_ms) / 1000, 2)
  end

  defp schedule(%{steps: steps, timer: nil} = state) when steps != %{},
    do: %{state | timer: Process.send_after(self(), :tick, @sample_ms)}

  defp schedule(state), do: state

  defp beam(%{steps: steps} = state) when steps == %{}, do: %{state | runtime: runtime()}

  defp beam(%{steps: steps} = state) do
    now = runtime()
    ms = now - state.runtime

    seen =
      for pid <- Process.list(),
          [group_leader: leader, reductions: reds] <-
            [Process.info(pid, [:group_leader, :reductions])],
          Map.has_key?(steps, leader),
          reduce: %{},
          do: (acc -> Map.update(acc, leader, %{pid => reds}, &Map.put(&1, pid, reds)))

    deltas =
      Map.new(steps, fn {leader, step} ->
        now = Map.get(seen, leader, %{})
        {leader, Enum.sum(for {pid, r} <- now, do: max(r - Map.get(step.reds, pid, 0), 0))}
      end)

    total = Enum.sum(Map.values(deltas))

    steps =
      Map.new(steps, fn {leader, step} ->
        share = if total > 0, do: ms * deltas[leader] / total, else: 0
        {leader, %{step | reds: Map.get(seen, leader, %{}), beam_ms: step.beam_ms + share}}
      end)

    %{state | steps: steps, runtime: now}
  end

  defp read(state) do
    server = self()
    roots = for {port, leader} <- state.live, os_pid = os_pid(port), do: {port, leader, os_pid}
    spawn(fn -> send(server, {:read, roots, table(for {_, _, pid} <- roots, do: pid)}) end)
    %{state | reading: true}
  end

  defp readings(steps, roots, :error) do
    for {_port, leader, _} <- roots, Map.has_key?(steps, leader), reduce: steps do
      acc -> put_in(acc[leader].ok, false)
    end
  end

  defp readings(steps, roots, table) do
    children = Enum.group_by(table, fn {_pid, {ppid, _ms}} -> ppid end, &elem(&1, 0))

    for {port, leader, os_pid} <- roots,
        Map.has_key?(steps, leader),
        tree = descend([os_pid], children, table, %{}),
        tree != %{},
        reduce: steps do
      acc ->
        update_in(acc[leader], fn step ->
          %{step | os: Map.merge(step.os, tree), read: MapSet.put(step.read, port)}
        end)
    end
  end

  defp descend([], _children, _table, acc), do: acc

  defp descend([pid | rest], children, table, acc) do
    case table do
      %{^pid => {_ppid, ms}} when not is_map_key(acc, pid) ->
        descend(Map.get(children, pid, []) ++ rest, children, table, Map.put(acc, pid, ms))

      _ ->
        descend(rest, children, table, acc)
    end
  end

  @doc false
  # The OS processes under `pids` as `pid => {ppid, cpu_ms}`, or `:error`;
  # on Linux only that tree is read.
  def table(pids) do
    case :os.type() do
      {:unix, :linux} ->
        if File.exists?("/proc/thread-self/children"),
          do: proc_tree(pids, clock_tick(), %{}),
          else: proc_table()

      _ ->
        ps_table()
    end
  rescue
    _ -> :error
  end

  defp proc_tree([], _tick, acc), do: acc

  defp proc_tree([pid | rest], tick, acc) when is_map_key(acc, pid),
    do: proc_tree(rest, tick, acc)

  defp proc_tree([pid | rest], tick, acc) do
    case File.read("/proc/#{pid}/stat") do
      {:ok, line} -> proc_tree(children(pid) ++ rest, tick, Map.put(acc, pid, stat(line, tick)))
      {:error, _} -> proc_tree(rest, tick, acc)
    end
  end

  defp children(pid) do
    case File.ls("/proc/#{pid}/task") do
      {:ok, tids} ->
        for tid <- tids,
            {:ok, text} <- [File.read("/proc/#{pid}/task/#{tid}/children")],
            child <- String.split(text),
            do: String.to_integer(child)

      {:error, _} ->
        []
    end
  end

  defp ps_table do
    {out, 0} = System.cmd("ps", ["-A", "-o", "pid=,ppid=,time="])

    for line <- String.split(out, "\n"),
        [pid, ppid, time] <- [String.split(line)],
        into: %{},
        do: {String.to_integer(pid), {String.to_integer(ppid), Watch.cpu_ms(time)}}
  end

  defp proc_table do
    tick = clock_tick()

    for entry <- File.ls!("/proc"),
        {pid, ""} <- [Integer.parse(entry)],
        {:ok, line} <- [File.read("/proc/#{entry}/stat")],
        {ppid, ms} <- [stat(line, tick)],
        into: %{},
        do: {pid, {ppid, ms}}
  end

  @doc false
  # `/proc/<pid>/stat`'s parent and its user and system time in milliseconds.
  def stat(line, tick) do
    {at, 2} = line |> :binary.matches(") ") |> List.last()
    rest = binary_part(line, at + 2, byte_size(line) - at - 2)
    [_state, ppid | more] = String.split(rest)
    [utime, stime] = Enum.slice(more, 9, 2)

    {String.to_integer(ppid),
     div((String.to_integer(utime) + String.to_integer(stime)) * 1000, tick)}
  end

  defp clock_tick do
    with nil <- :persistent_term.get({__MODULE__, :tick}, nil) do
      tick =
        case System.cmd("getconf", ["CLK_TCK"], stderr_to_stdout: true) do
          {out, 0} -> String.to_integer(String.trim(out))
          _ -> 100
        end

      :persistent_term.put({__MODULE__, :tick}, tick)
      tick
    end
  end

  defp runtime, do: elem(:erlang.statistics(:runtime), 0)
end
