defmodule LagrangeConsole.Figures do
  @moduledoc """
  A machine's load figures (`monitoring-console/FR-001`, `FR-009`): CPU
  busy over all cores, memory used, disk per mount with its days until
  full at the last 7 days' rate, load against the core count, the BEAM run
  queue and network, each `:not_collected` when the source sent none.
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
  @week 7 * 86_400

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
      network: @network
    }

  @doc "The figures of `source` over the last `seconds` (default an hour), each with its points."
  @spec card(struct(), pos_integer()) :: map()
  def card(source, seconds \\ 3600) do
    cpu = Reads.series(@cpu, source, seconds).points
    memory = Reads.series(@memory, source, seconds).points
    used = Enum.filter(memory, &Reads.tagged?(&1, %{"system.memory.state" => "used"}))
    disk = Reads.series(@disk, source, seconds).points
    network = Reads.series(@network, source, seconds).points

    %{
      cpu: figure(cpu, & &1),
      memory: memory_figure(used, memory),
      disk: figure(disk, & &1),
      network: figure(network, & &1)
    }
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

  @doc "The latest value of `metric` from `source` in the last `seconds`, or `:not_collected`."
  @spec latest(struct(), String.t(), pos_integer()) :: number() | :not_collected
  def latest(source, metric, seconds \\ 3600) do
    case Reads.series(metric, source, seconds).points do
      [] -> :not_collected
      points -> List.last(points).value
    end
  end

  @doc "`bytes` in GB, rounded."
  @spec gb(number()) :: String.t()
  def gb(bytes), do: "#{round(bytes / 1.0e9)} GB"

  @doc "`share` as a whole percentage."
  @spec percent(number() | nil) :: String.t()
  def percent(nil), do: "-"
  def percent(share), do: "#{round(share * 100)} %"
end
