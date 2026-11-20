defmodule Gatehouse.Gates.Yield do
  @moduledoc """
  Other steps yield the CPU to the suite lanes (`testing/FR-1313`, design
  D3): while a gate's suites step runs and the lane pool holds or queues a
  lane, each OS process a port of another step opened, with its
  descendants, runs at niceness 10 or more. The lanes keep the gate's.
  A sweeper renices them once a cadence. The same walk names the processes
  a stopped step leaves (`processes/1`).
  """

  @niceness 10
  @hops 4

  @doc """
  Starts the sweeper, linked to the caller. `lanes:` a function giving the
  lane pool (the gate's registered pool by default), `cadence:` the
  milliseconds between sweeps.
  """
  @spec start(keyword()) :: pid()
  def start(opts \\ []) do
    state = %{
      lanes: Keyword.get(opts, :lanes, fn -> Process.whereis(:gatehouse_lane_slots) end),
      cadence: Keyword.get(opts, :cadence, 1_000),
      steps: %{}
    }

    spawn_link(fn ->
      tick(state.cadence)
      loop(state)
    end)
  end

  @doc "Tells `yield` that the step whose output goes to `leader` runs; nil does nothing."
  @spec step(pid() | nil, pid(), Gatehouse.Step.t()) :: :ok
  def step(nil, _leader, _step), do: :ok

  def step(yield, leader, step) do
    send(yield, {:step, leader, step.suites})
    :ok
  end

  @doc "Tells `yield` that the step whose output went to `leader` ended."
  @spec done(pid() | nil, pid()) :: :ok
  def done(nil, _leader), do: :ok

  def done(yield, leader) do
    send(yield, {:done, leader})
    :ok
  end

  @doc "Stops `yield`."
  @spec stop(pid() | nil) :: :ok
  def stop(nil), do: :ok

  def stop(yield) do
    Process.unlink(yield)
    Process.exit(yield, :kill)
    :ok
  end

  defp loop(state) do
    receive do
      {:step, leader, suites?} ->
        loop(put_in(state.steps[leader], suites?))

      {:done, leader} ->
        loop(%{state | steps: Map.delete(state.steps, leader)})

      :sweep ->
        if yielding?(state), do: sweep(for {leader, false} <- state.steps, do: leader)
        tick(state.cadence)
        loop(state)
    end
  end

  defp tick(cadence), do: Process.send_after(self(), :sweep, cadence)

  defp yielding?(state) do
    Enum.any?(state.steps, fn {_leader, suites?} -> suites? end) and lanes?(state.lanes.())
  end

  defp lanes?(pool) when is_pid(pool) do
    ref = make_ref()
    send(pool, {:status, self(), ref})

    receive do
      {^ref, %{held: held, waiting: waiting}} -> held != [] or waiting != []
    after
      1_000 -> false
    end
  end

  defp lanes?(_pool), do: false

  @doc """
  The processes of the step whose output goes to `leader`, for a stop
  (`testing/FR-1308`): its BEAM processes, registered ones left out since
  a step may start a pool the gate shares, and the OS processes their
  ports opened with every descendant.
  """
  @spec processes(pid()) :: {[pid()], [pos_integer()]}
  def processes(leader) do
    leaders = MapSet.new([leader])

    beam =
      for pid <- Process.list(),
          pid != self(),
          stepped?(pid, leaders, @hops),
          Process.info(pid, :registered_name) == {:registered_name, []},
          do: pid

    os =
      case os_roots(leaders) do
        [] -> []
        roots -> roots |> tree() |> elem(0)
      end

    {beam, os}
  end

  defp sweep([]), do: :ok

  defp sweep(leaders) do
    roots = os_roots(MapSet.new(leaders))
    if roots != [], do: roots |> under() |> renice()
  end

  # The OS processes the ports of the leaders' processes opened.
  defp os_roots(leaders) do
    for port <- Port.list(),
        {:connected, owner} <- [Port.info(port, :connected)],
        stepped?(owner, leaders, @hops),
        {:os_pid, pid} when is_integer(pid) <- [Port.info(port, :os_pid)],
        do: pid
  end

  # A process whose group leader, or a leader up its chain, is a step's.
  defp stepped?(_pid, _leaders, 0), do: false

  defp stepped?(pid, leaders, hops) do
    case Process.info(pid, :group_leader) do
      {:group_leader, leader} ->
        MapSet.member?(leaders, leader) or
          (leader != pid and stepped?(leader, leaders, hops - 1))

      nil ->
        false
    end
  end

  # The processes `roots` and their descendants below the niceness.
  defp under(roots) do
    {pids, nice} = tree(roots)
    Enum.filter(pids, &(Map.get(nice, &1, @niceness) < @niceness))
  end

  # The processes `roots` and their descendants, and each one's niceness, from `ps`.
  defp tree(roots) do
    {out, _} = System.cmd("ps", ["-A", "-o", "pid=,ppid=,ni="], stderr_to_stdout: true)

    rows =
      for line <- String.split(out, "\n", trim: true),
          [pid, ppid, ni] <- [String.split(line)],
          {pid, ""} <- [Integer.parse(pid)],
          {ppid, ""} <- [Integer.parse(ppid)],
          {ni, ""} <- [Integer.parse(ni)],
          do: {pid, ppid, ni}

    children = Enum.group_by(rows, &elem(&1, 1), &elem(&1, 0))
    nice = Map.new(rows, fn {pid, _ppid, ni} -> {pid, ni} end)
    {descend(roots, children, MapSet.new()), nice}
  end

  defp descend([], _children, seen), do: MapSet.to_list(seen)

  defp descend([pid | rest], children, seen) do
    if MapSet.member?(seen, pid),
      do: descend(rest, children, seen),
      else: descend(Map.get(children, pid, []) ++ rest, children, MapSet.put(seen, pid))
  end

  defp renice([]), do: :ok

  defp renice(pids) do
    System.cmd("renice", ["#{@niceness}", "-p" | Enum.map(pids, &Integer.to_string/1)],
      stderr_to_stdout: true
    )

    :ok
  end
end
