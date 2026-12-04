defmodule LagrangeConsole.Figures do
  @moduledoc """
  A machine's load figures (`monitoring-console/FR-001`, `FR-009`): CPU
  busy over all cores and by mode, memory used and page cache, disk per
  mount with its days until full at the last 7 days' rate, load against
  the core count, the BEAM run queue and processes, network rates and busy
  hours, and the memory alarm with its raised spans (`FR-013`), each
  `:not_collected` when the source sent none.
  """
  alias LagrangeConsole.Reads

  @cpu "system.cpu.utilization"
  @load "system.cpu.load_average.1m"
  @cores "system.cpu.logical.count"
  @memory "system.memory.usage"
  @disk "system.filesystem.usage"
  @size "system.filesystem.limit"
  @run_queue "lagrange.beam.run_queue"
  @network "system.network.io"
  @mount "system.filesystem.mountpoint"
  @load5 "system.cpu.load_average.5m"
  @load15 "system.cpu.load_average.15m"
  @cpu_mode "system.cpu.mode.utilization"
  @memory_limit "system.memory.limit"
  @page_cache "system.memory.page_cache"
  @processes "lagrange.beam.processes"
  @uptime "system.uptime"
  @direction "network.io.direction"
  @alarm "system.memory.alarm"
  @week 7 * 86_400
  @weeks 28 * 86_400

  @doc "The metric names behind each figure."
  @spec metrics() :: %{atom() => String.t()}
  def metrics,
    do: %{
      cpu: @cpu,
      load: @load,
      cores: @cores,
      memory: @memory,
      disk: @disk,
      disk_size: @size,
      run_queue: @run_queue,
      network: @network,
      load5: @load5,
      load15: @load15,
      cpu_mode: @cpu_mode,
      memory_limit: @memory_limit,
      page_cache: @page_cache,
      processes: @processes,
      uptime: @uptime,
      memory_alarm: @alarm
    }

  @doc "The figures of `source` over the last `seconds` (default an hour), each with its points."
  @spec card(struct(), pos_integer()) :: map()
  def card(source, seconds \\ 3600) do
    cpu = Reads.series(@cpu, source, seconds).points
    memory = Reads.series(@memory, source, seconds).points
    used = Enum.filter(memory, &Reads.tagged?(&1, %{"system.memory.state" => "used"}))
    disk = Reads.series(@disk, source, seconds).points
    network = Reads.series(@network, source, seconds).points
    sizes = Reads.series(@size, source, seconds).points

    %{
      cpu: figure(cpu, & &1),
      cores: latest(source, @cores, seconds),
      memory: memory_figure(used, memory),
      disk: disk_figure(disk, sizes),
      network: network_figure(network),
      alarm: latest(source, @alarm, seconds)
    }
  end

  defp disk_figure([], _sizes), do: :not_collected

  defp disk_figure(points, sizes) do
    mount = List.last(points).tags[@mount]
    mine = Enum.filter(points, &(&1.tags[@mount] == mount))
    size = sizes |> Enum.filter(&(&1.tags[@mount] == mount)) |> List.last()
    %{now: List.last(mine).value, size: size && size.value, mount: mount, points: mine}
  end

  defp network_figure(points) do
    case {rate(points, "receive"), rate(points, "transmit")} do
      {[], []} ->
        :not_collected

      {rx, tx} ->
        %{
          now: last_value(rx) + last_value(tx),
          rx: last_value(rx),
          tx: last_value(tx),
          points: rx
        }
    end
  end

  defp last_value([]), do: 0
  defp last_value(points), do: List.last(points).value

  @doc "The per-second rate of the cumulative `system.network.io` points of `direction`."
  @spec rate([map()], String.t()) :: [map()]
  def rate(points, direction) do
    points
    |> Enum.filter(&(&1.tags[@direction] == direction))
    |> Enum.sort_by(&DateTime.to_unix(&1.at, :microsecond))
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.flat_map(fn [a, b] ->
      seconds = DateTime.diff(b.at, a.at, :millisecond) / 1000

      if seconds > 0 and b.value >= a.value,
        do: [%{at: b.at, value: (b.value - a.value) / seconds, tags: b.tags}],
        else: []
    end)
  end

  @doc "The mean CPU busy share of `source` per weekday and hour, and per day, over the last 4 weeks."
  @spec busy_hours(struct(), DateTime.t()) :: %{cells: list(), days: list()} | :not_collected
  def busy_hours(source, now) do
    case Reads.series(@cpu, source, {DateTime.add(now, -@weeks), now}).points do
      [] ->
        :not_collected

      points ->
        mean = fn list -> Float.round(Enum.sum(list) / length(list), 3) end

        cells =
          points
          |> Enum.group_by(&{Date.day_of_week(&1.at) - 1, &1.at.hour}, & &1.value)
          |> Enum.map(fn {{day, hour}, values} -> [hour, day, mean.(values)] end)

        days =
          points
          |> Enum.group_by(&Date.to_iso8601(DateTime.to_date(&1.at)), & &1.value)
          |> Enum.map(fn {day, values} -> [day, mean.(values)] end)
          |> Enum.sort()

        %{cells: cells, days: days}
    end
  end

  defp figure([], _f), do: :not_collected
  defp figure(points, f), do: %{now: f.(List.last(points).value), points: points}

  defp memory_figure([], _all), do: :not_collected

  defp memory_figure(used, all) do
    last = List.last(used)
    total = all |> Enum.filter(&(&1.at == last.at)) |> Enum.map(& &1.value) |> Enum.sum()
    %{now: if(total > 0, do: last.value / total), bytes: last.value, points: used}
  end

  @doc "Each mount's used and free bytes now and its days until full at the last 7 days' rate."
  @spec disks(struct()) :: [map()] | :not_collected
  def disks(source) do
    used = Reads.series(@disk, source, @week).points
    sizes = Reads.series(@size, source, @week).points

    case Enum.group_by(used, & &1.tags[@mount]) do
      empty when empty == %{} ->
        :not_collected

      mounts ->
        for {mount, points} <- Enum.sort(mounts) do
          points = Enum.sort_by(points, &DateTime.to_unix(&1.at, :microsecond))
          first = hd(points)
          last = List.last(points)
          size = sizes |> Enum.filter(&(&1.tags[@mount] == mount)) |> List.last()
          free = size && size.value - last.value
          days = DateTime.diff(last.at, first.at) / 86_400
          rate = if days > 0, do: (last.value - first.value) / days

          %{
            mount: mount,
            used: last.value,
            free: free,
            rate: rate,
            full_in_days: if(free && rate && rate > 0, do: free / rate)
          }
        end
    end
  end

  @doc "A chart reader of the share of `source`'s memory in use."
  @spec memory_share(struct()) :: (DateTime.t(), DateTime.t() -> map())
  def memory_share(source) do
    fn from, to ->
      read = Reads.series(@memory, source, {from, to})
      by_time = Enum.group_by(read.points, & &1.at)

      points =
        for {at, all} <-
              Enum.sort_by(by_time, fn {at, _} -> DateTime.to_unix(at, :microsecond) end),
            used <- [Enum.find(all, &Reads.tagged?(&1, %{"system.memory.state" => "used"}))],
            used != nil,
            total = Enum.sum(Enum.map(all, & &1.value)),
            total > 0,
            do: %{at: at, value: used.value / total, tags: %{}}

      %{read | points: points}
    end
  end

  @doc "A chart reader of the used share of `source`'s filesystem at `mount`."
  @spec disk_share(struct(), String.t()) :: (DateTime.t(), DateTime.t() -> map())
  def disk_share(source, mount) do
    fn from, to ->
      read = Reads.series(@disk, source, {from, to})

      sizes =
        Reads.series(@size, source, {from, to}).points |> Enum.filter(&(&1.tags[@mount] == mount))

      size = sizes |> List.last()

      points =
        for p <- read.points,
            p.tags[@mount] == mount,
            size && size.value > 0,
            do: %{p | value: p.value / size.value}

      %{read | points: points}
    end
  end

  @doc "The CPU modes `source` reported in the last hour, busiest first, idle left out."
  @spec cpu_modes(struct()) :: [String.t()]
  def cpu_modes(source) do
    Reads.series(@cpu_mode, source, 3600).points
    |> Enum.group_by(& &1.tags["cpu.mode"], & &1.value)
    |> Enum.reject(fn {mode, _} -> mode in [nil, "idle"] end)
    |> Enum.sort_by(fn {_, values} -> -Enum.sum(values) end)
    |> Enum.map(&elem(&1, 0))
  end

  @doc "A chart reader of the per-second rate of `source`'s network `direction`."
  @spec network_rate(struct(), String.t()) :: (DateTime.t(), DateTime.t() -> map())
  def network_rate(source, direction) do
    fn from, to ->
      read = Reads.series(@network, source, {from, to})
      %{read | points: rate(read.points, direction)}
    end
  end

  @doc "A chart band reader of the spans `source`'s memory alarm was raised, as `[from_ms, to_ms]` pairs."
  @spec memory_alarm(struct()) :: (DateTime.t(), DateTime.t() -> [[integer()]])
  def memory_alarm(source) do
    fn from, to -> raised_spans(Reads.series(@alarm, source, {from, to}).points, to) end
  end

  @doc """
  The spans in which `points` were raised, as `[from_ms, to_ms]` pairs: a
  point is raised when its maximum (its value when it has none) is above
  0, and a span ends at the next point that is not, or at `now`.
  """
  @spec raised_spans([map()], DateTime.t()) :: [[integer()]]
  def raised_spans(points, now) do
    {spans, open} =
      points
      |> Enum.sort_by(&DateTime.to_unix(&1.at, :millisecond))
      |> Enum.reduce({[], nil}, fn p, {spans, open} ->
        at = DateTime.to_unix(p.at, :millisecond)

        case {raised?(p), open} do
          {true, nil} -> {spans, at}
          {false, nil} -> {spans, nil}
          {true, start} -> {spans, start}
          {false, start} -> {[[start, at] | spans], nil}
        end
      end)

    spans = if open, do: [[open, DateTime.to_unix(now, :millisecond)] | spans], else: spans
    Enum.reverse(spans)
  end

  defp raised?(point) do
    peak = point[:max] || point.value
    is_number(peak) and peak > 0
  end

  @doc "The latest value of `metric` from `source` in the last `seconds`, or `:not_collected`."
  @spec latest(struct(), String.t(), pos_integer()) :: number() | :not_collected
  def latest(source, metric, seconds \\ 3600) do
    case Reads.series(metric, source, seconds).points do
      [] -> :not_collected
      points -> List.last(points).value
    end
  end
end
