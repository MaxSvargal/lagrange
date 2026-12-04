defmodule Lagrange.Observability.Agent.Sampler do
  @moduledoc """
  One sample of the host as an OTLP metrics body (`observability/FR-016`):
  CPU utilization in total and per mode, the core count, load over it, memory
  used, free, total and in the page cache, each configured filesystem's usage
  and size, the system memory alarm (`FR-032`), the node's run queue and
  process count, read through `:os_mon` on Linux and macOS, and network
  bytes and uptime from `/proc` on Linux. A reading the system does not
  give is left out.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined, [:cpu_sup, :memsup, :disksup, :alarm_handler]}

  @doc """
  Starts `:os_mon` with its disk alarms off and the system memory alarm at
  `memory_alarm`, a share of total memory (`observability/FR-032`).
  """
  @spec start(float()) :: :ok
  def start(memory_alarm \\ 0.9) do
    Application.put_env(:os_mon, :start_os_sup, false)
    Application.put_env(:os_mon, :disk_almost_full_threshold, 1.0)
    Application.put_env(:os_mon, :system_memory_high_watermark, memory_alarm)
    {:ok, _apps} = Application.ensure_all_started(:os_mon)
    :memsup.set_sysmem_high_watermark(memory_alarm)
    :ok
  end

  @doc "1 while `alarms` hold the system memory alarm, else 0."
  @spec memory_alarm([{term(), term()}]) :: 0 | 1
  def memory_alarm(alarms) do
    if Enum.any?(alarms, &match?({:system_memory_high_watermark, _}, &1)), do: 1, else: 0
  end

  @doc """
  The metrics body for `now`, with the given `filesystems:` and `extra:` gauges;
  `proc:` (`%{net_dev: text, uptime: text}`) stands in for the `/proc` files,
  `memory_alarm:` (0 or 1) for the alarm handler.
  """
  @spec sample(DateTime.t(), keyword()) :: map()
  def sample(now, opts \\ []) do
    time = now |> DateTime.to_unix(:nanosecond) |> Integer.to_string()
    cores = :erlang.system_info(:logical_processors_available)
    cores = if is_integer(cores), do: cores, else: :erlang.system_info(:logical_processors)

    proc = Keyword.get(opts, :proc, %{})

    points =
      cpu() ++
        [{"system.cpu.logical.count", "{cpu}", cores, %{}}] ++
        load(cores) ++
        memory() ++
        [{"system.memory.alarm", "1", Keyword.get_lazy(opts, :memory_alarm, &raised/0), %{}}] ++
        filesystems(Keyword.get(opts, :filesystems, ["/"])) ++
        [
          {"lagrange.beam.run_queue", "{tasks}", :erlang.statistics(:run_queue), %{}},
          {"lagrange.beam.processes", "{process}", :erlang.system_info(:process_count), %{}}
        ] ++
        network(proc_file(proc, :net_dev, "/proc/net/dev")) ++
        uptime(proc_file(proc, :uptime, "/proc/uptime")) ++
        Keyword.get(opts, :extra, [])

    %{
      "resourceMetrics" => [
        %{
          "resource" => %{"attributes" => attributes(resource())},
          "scopeMetrics" => [
            %{
              "scope" => %{"name" => "lagrange.observe.agent"},
              "metrics" => Enum.map(points, &metric(&1, time))
            }
          ]
        }
      ]
    }
  end

  @modes %{
    user: "user",
    nice_user: "nice",
    kernel: "system",
    wait: "wait",
    hard_irq: "irq",
    soft_irq: "softirq",
    steal: "steal",
    idle: "idle"
  }

  defp cpu do
    case :cpu_sup.util([:detailed]) do
      {_cpus, busy, non_busy, _misc} when is_list(busy) and is_list(non_busy) ->
        total = busy |> Enum.map(&elem(&1, 1)) |> Enum.sum()

        [{"system.cpu.utilization", "1", total / 100, %{}}] ++
          for {mode, share} <- busy ++ non_busy, is_number(share) do
            name = Map.get_lazy(@modes, mode, fn -> to_string(mode) end)
            {"system.cpu.mode.utilization", "1", share / 100, %{"cpu.mode" => name}}
          end

      _ ->
        case :cpu_sup.util() do
          busy when is_number(busy) -> [{"system.cpu.utilization", "1", busy / 100, %{}}]
          _ -> []
        end
    end
  end

  defp load(cores) do
    for {name, avg} <- [
          {"system.cpu.load_average.1m", :cpu_sup.avg1()},
          {"system.cpu.load_average.5m", :cpu_sup.avg5()},
          {"system.cpu.load_average.15m", :cpu_sup.avg15()}
        ],
        is_integer(avg),
        do: {name, "{thread}", avg / 256 / cores, %{}}
  end

  defp raised, do: memory_alarm(:alarm_handler.get_alarms())

  defp memory do
    data = :memsup.get_system_memory_data()
    total = data[:total_memory] || data[:system_total_memory]
    free = data[:available_memory] || data[:free_memory]

    usage =
      if is_integer(total) and is_integer(free),
        do: [
          {"system.memory.usage", "By", total - free, %{"system.memory.state" => "used"}},
          {"system.memory.usage", "By", free, %{"system.memory.state" => "free"}}
        ],
        else: []

    limit = if is_integer(total), do: [{"system.memory.limit", "By", total, %{}}], else: []

    cache =
      case Enum.filter([data[:cached_memory], data[:buffered_memory]], &is_integer/1) do
        [] -> []
        bytes -> [{"system.memory.page_cache", "By", Enum.sum(bytes), %{}}]
      end

    usage ++ limit ++ cache
  end

  defp proc_file(proc, key, path) do
    Map.get_lazy(proc, key, fn ->
      case File.read(path) do
        {:ok, text} -> text
        {:error, _} -> nil
      end
    end)
  end

  defp network(nil), do: []

  defp network(text) do
    totals =
      for line <- String.split(text, "\n"),
          [name, counters] <- [String.split(line, ":", parts: 2)],
          String.trim(name) != "lo",
          [rx, _, _, _, _, _, _, _, tx | _] <- [String.split(counters)],
          {rx, ""} <- [Integer.parse(rx)],
          {tx, ""} <- [Integer.parse(tx)],
          reduce: nil do
        nil -> {rx, tx}
        {r, t} -> {r + rx, t + tx}
      end

    case totals do
      nil ->
        []

      {rx, tx} ->
        [
          {"system.network.io", "By", rx, %{"network.io.direction" => "receive"}},
          {"system.network.io", "By", tx, %{"network.io.direction" => "transmit"}}
        ]
    end
  end

  defp uptime(nil), do: []

  defp uptime(text) do
    with [first | _] <- String.split(text),
         {seconds, _} <- Float.parse(first) do
      [{"system.uptime", "s", seconds, %{}}]
    else
      _ -> []
    end
  end

  defp filesystems(mounts) do
    for {mount, kbytes, percent} <- :disksup.get_disk_data(),
        mount = to_string(mount),
        mount in mounts,
        point <- [
          {"system.filesystem.usage", "By", div(kbytes * 1024 * percent, 100)},
          {"system.filesystem.limit", "By", kbytes * 1024}
        ] do
      Tuple.insert_at(point, 3, %{"system.filesystem.mountpoint" => mount})
    end
  end

  defp resource do
    {_family, os} = :os.type()

    %{
      "host.name" => :net.gethostname() |> elem(1) |> to_string(),
      "host.arch" => :erlang.system_info(:system_architecture) |> to_string(),
      "os.type" => Atom.to_string(os),
      "service.version" => to_string(Application.spec(:lagrange_observability, :vsn))
    }
  end

  defp metric({name, unit, value, attrs}, time) do
    %{
      "name" => name,
      "unit" => unit,
      "gauge" => %{
        "dataPoints" => [
          Map.merge(
            %{"timeUnixNano" => time, "attributes" => attributes(attrs)},
            if(is_integer(value),
              do: %{"asInt" => Integer.to_string(value)},
              else: %{"asDouble" => value}
            )
          )
        ]
      }
    }
  end

  @doc "OTLP attributes from a map of string values."
  @spec attributes(map()) :: [map()]
  def attributes(map),
    do: for({key, value} <- map, do: %{"key" => key, "value" => %{"stringValue" => value}})
end
