defmodule Gatehouse.HeavyRun.Queue.Watch do
  @moduledoc """
  The hang watch of a running queue run (`testing/FR-1356`). Every
  `min(60 s, hang_ms / 6)` it samples the process tree under the run's guard:
  its pids and their CPU time, from `/proc` on Linux and `ps` elsewhere. A
  span is active when the run printed, the tree's pid set changed or its CPU
  time rose by at least 1% of the span; a run whose last active span ended
  `hang_ms` ago is hung. A `hang_ms` of 0 or nil turns the watch off.
  """
  @moduledoc tier: :internal

  @max_span_ms 60_000
  @min_span_ms 100

  @type t :: %{
          hang_ms: non_neg_integer() | nil,
          pid: String.t(),
          span_ms: pos_integer(),
          at: integer(),
          active_at: integer(),
          output?: boolean(),
          tree: {MapSet.t(), non_neg_integer()} | nil
        }

  @doc "A watch of the tree under OS pid `pid`, started at monotonic `now` ms."
  @spec new(non_neg_integer() | nil, String.t(), integer()) :: t()
  def new(hang_ms, pid, now) do
    span_ms =
      if hang_ms in [nil, 0],
        do: @max_span_ms,
        else: hang_ms |> div(6) |> min(@max_span_ms) |> max(@min_span_ms)

    %{
      hang_ms: hang_ms,
      pid: pid,
      span_ms: span_ms,
      at: now,
      active_at: now,
      output?: false,
      tree: nil
    }
  end

  @doc "How often the runner should look at the watch, in ms."
  @spec span(t()) :: pos_integer()
  def span(watch), do: watch.span_ms

  @doc "Notes that the run printed."
  @spec output(t()) :: t()
  def output(watch), do: %{watch | output?: true}

  @doc """
  Samples the tree when a span passed: `{:hung, quiet_ms}` once the run was
  quiet for `hang_ms`, else the watch.
  """
  @spec tick(t(), integer()) :: {:ok, t()} | {:hung, non_neg_integer()}
  def tick(%{hang_ms: off} = watch, _now) when off in [nil, 0], do: {:ok, watch}
  def tick(watch, now) when now - watch.at < watch.span_ms, do: {:ok, watch}

  def tick(watch, now) do
    tree = tree(watch.pid)
    span = now - watch.at
    active = watch.output? or active?(watch.tree, tree, span)
    active_at = if active, do: now, else: watch.active_at
    watch = %{watch | at: now, output?: false, tree: tree, active_at: active_at}
    quiet = now - active_at
    if quiet >= watch.hang_ms, do: {:hung, quiet}, else: {:ok, watch}
  end

  defp active?(nil, _tree, _span), do: true

  defp active?({pids, cpu}, {now_pids, now_cpu}, span),
    do: pids != now_pids or (now_cpu - cpu) * 100 >= span

  @doc """
  The pids of the tree under `pid`, itself included, and their CPU time in
  ms, less that of the pids in `uncounted`. The `ps` that samples is not in
  it.
  """
  @spec tree(String.t(), [String.t()]) :: {MapSet.t(), non_neg_integer()}
  def tree(pid, uncounted \\ []) do
    table = table()
    children = Enum.group_by(table, &elem(&1, 1), &elem(&1, 0))
    cpu = Map.new(table, fn {p, _ppid, ms} -> {p, ms} end)
    pids = descend([pid], children, MapSet.new())
    counted = Enum.reject(pids, &(&1 in uncounted))
    {pids, counted |> Enum.map(&Map.get(cpu, &1, 0)) |> Enum.sum()}
  end

  @doc "Every OS process as `{pid, ppid, cpu_ms}`, the sampling `ps` left out."
  @spec table() :: [{String.t(), String.t(), non_neg_integer()}]
  def table, do: if(File.exists?("/proc/self/stat"), do: proc(), else: ps())

  defp descend([], _children, seen), do: seen

  defp descend([pid | rest], children, seen) do
    if MapSet.member?(seen, pid),
      do: descend(rest, children, seen),
      else: descend(Map.get(children, pid, []) ++ rest, children, MapSet.put(seen, pid))
  end

  # ⚠️ `/proc/PID/stat` from the state on, after the command's closing parenthesis: ppid is
  # the second field, utime and stime the 12th and 13th, in clock ticks of 10 ms.
  defp proc do
    for dir <- Path.wildcard("/proc/[0-9]*"),
        {:ok, stat} <- [File.read(Path.join(dir, "stat"))],
        [{at, _} | _] <- [stat |> :binary.matches(") ") |> Enum.reverse()],
        fields = stat |> binary_part(at + 2, byte_size(stat) - at - 2) |> String.split(),
        length(fields) > 12 do
      ticks = String.to_integer(Enum.at(fields, 11)) + String.to_integer(Enum.at(fields, 12))
      {Path.basename(dir), Enum.at(fields, 1), ticks * 10}
    end
  end

  # ⚠️ Through a port, to leave out the `ps` itself, a child of a watched BEAM.
  defp ps do
    port =
      Port.open({:spawn_executable, System.find_executable("ps")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["-A", "-o", "pid=,ppid=,time="]
      ])

    # ⚠️ A `ps` that ended first has closed its port: no pid to leave out.
    self_pid = with {:os_pid, pid} <- Port.info(port, :os_pid), do: Integer.to_string(pid)

    case collect(port, []) do
      {out, 0} ->
        for line <- String.split(out, "\n", trim: true),
            [pid, ppid, time] <- [String.split(line)],
            pid != self_pid,
            do: {pid, ppid, cpu_ms(time)}

      _ ->
        []
    end
  end

  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} -> collect(port, [acc | data])
      {^port, {:exit_status, status}} -> {IO.iodata_to_binary(acc), status}
    end
  end

  @doc false
  # `ps` CPU time: `[[DD-]HH:]MM:SS[.cc]`.
  @spec cpu_ms(String.t()) :: non_neg_integer()
  def cpu_ms(time) do
    {days, clock} =
      case String.split(time, "-", parts: 2) do
        [days, clock] -> {String.to_integer(days), clock}
        [clock] -> {0, clock}
      end

    seconds =
      clock
      |> String.split(":")
      |> Enum.reduce(0.0, fn part, total -> total * 60 + parse(part) end)

    round((days * 86_400 + seconds) * 1000)
  end

  defp parse(part) do
    case Float.parse(part) do
      {value, _} -> value
      :error -> 0.0
    end
  end
end
