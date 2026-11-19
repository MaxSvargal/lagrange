defmodule Gatehouse.StepCpu do
  @moduledoc """
  The CPU seconds a gate step used (`testing/FR-1388`): the OS processes its
  ports started, each counted to its last reading, plus the BEAM's own CPU
  while it ran, shared among the running steps by their reductions. A step
  is the set of processes sharing its group leader.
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
    GenServer.call(__MODULE__, {:stop, Process.group_leader()})
  catch
    :exit, _ -> nil
  end

  @impl true
  def init(nil) do
    # Started from a step, it would otherwise count as one of that step's processes.
    if user = Process.whereis(:user), do: Process.group_leader(self(), user)
    {:ok, %{steps: %{}, runtime: runtime(), timer: nil, reading: false}}
  end

  @impl true
  def handle_call({:start, owner, leader}, _from, state) do
    state = beam(state)
    step = %{ref: Process.monitor(owner), os: %{}, reds: %{}, beam_ms: 0, ok: true}
    state = %{state | steps: Map.put(state.steps, leader, step)}
    {:reply, :ok, schedule(state)}
  end

  def handle_call({:stop, leader}, _from, state) do
    state = beam(state)

    case Map.pop(state.steps, leader) do
      {nil, _steps} ->
        {:reply, nil, state}

      {step, steps} ->
        Process.demonitor(step.ref, [:flush])
        {:reply, seconds(step), %{state | steps: steps}}
    end
  end

  @impl true
  def handle_info(:tick, state),
    do: {:noreply, state |> beam() |> os() |> Map.put(:timer, nil) |> schedule()}

  def handle_info({:os, roots, usages}, state),
    do: {:noreply, %{state | steps: read(state.steps, roots, usages), reading: false}}

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    steps = for {leader, step} <- state.steps, step.ref != ref, into: %{}, do: {leader, step}
    {:noreply, %{state | steps: steps}}
  end

  defp schedule(%{steps: steps, timer: nil} = state) when steps != %{},
    do: %{state | timer: Process.send_after(self(), :tick, @sample_ms)}

  defp schedule(state), do: state

  defp seconds(%{ok: false}), do: nil

  defp seconds(step),
    do: Float.round((Enum.sum(Map.values(step.os)) + step.beam_ms) / 1000, 2)

  # The VM's CPU since the last reading, shared by each step's reductions
  # since then; evenly when no step ran a reduction.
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
        share = if total > 0, do: ms * deltas[leader] / total, else: ms / map_size(steps)
        {leader, %{step | reds: Map.get(seen, leader, %{}), beam_ms: step.beam_ms + share}}
      end)

    %{state | steps: steps, runtime: now}
  end

  # Each step's OS processes: the trees under the ports its processes own,
  # read by one `ps` in a process of its own so a step's start and stop
  # never wait on it.
  defp os(%{reading: true} = state), do: state

  defp os(%{steps: steps} = state) do
    roots =
      for port <- Port.list(),
          {:os_pid, os_pid} when is_integer(os_pid) <- [Port.info(port, :os_pid)],
          {:connected, owner} <- [Port.info(port, :connected)],
          {:group_leader, leader} <- [Process.info(owner, :group_leader)],
          Map.has_key?(steps, leader),
          do: {leader, os_pid}

    if roots == [] do
      state
    else
      server = self()
      spawn(fn -> send(server, {:os, roots, usages(roots)}) end)
      %{state | reading: true}
    end
  end

  defp usages(roots) do
    Watch.usages(Enum.map(roots, &elem(&1, 1)))
  rescue
    _ -> :error
  end

  # Every process kept at its last CPU reading; a failed read marks the
  # steps it was for unmeasured.
  defp read(steps, roots, usages) do
    for {leader, root} <- roots, Map.has_key?(steps, leader), reduce: steps do
      acc ->
        case usages do
          :error ->
            put_in(acc[leader].ok, false)

          usages ->
            cpu = Map.new(usages[root], fn {pid, {_rss, ms}} -> {pid, ms} end)
            update_in(acc[leader].os, &Map.merge(&1, cpu))
        end
    end
  end

  defp runtime, do: elem(:erlang.statistics(:runtime), 0)
end
