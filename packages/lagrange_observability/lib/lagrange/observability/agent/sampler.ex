defmodule Lagrange.Observability.Agent.Sampler do
  @moduledoc """
  One sample of the host as an OTLP metrics body (`observability/FR-016`):
  CPU utilization, the core count, load over it, memory used and free, each
  configured filesystem's usage and size and the node's run queue, read through
  `:os_mon` on Linux and macOS. A reading the system does not give is left out.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined, [:cpu_sup, :memsup, :disksup]}

  @doc "Starts `:os_mon` with its disk alarms off."
  @spec start() :: :ok
  def start do
    Application.put_env(:os_mon, :start_os_sup, false)
    Application.put_env(:os_mon, :disk_almost_full_threshold, 1.0)
    Application.put_env(:os_mon, :system_memory_high_watermark, 1.0)
    {:ok, _apps} = Application.ensure_all_started(:os_mon)
    :ok
  end

  @doc "The metrics body for `now`, with the given filesystems and extra gauges."
  @spec sample(DateTime.t(), keyword()) :: map()
  def sample(now, opts \\ []) do
    time = now |> DateTime.to_unix(:nanosecond) |> Integer.to_string()
    cores = :erlang.system_info(:logical_processors_available)
    cores = if is_integer(cores), do: cores, else: :erlang.system_info(:logical_processors)

    points =
      cpu() ++
        [{"system.cpu.logical.count", "{cpu}", cores, %{}}] ++
        load(cores) ++
        memory() ++
        filesystems(Keyword.get(opts, :filesystems, ["/"])) ++
        [{"lagrange.beam.run_queue", "{tasks}", :erlang.statistics(:run_queue), %{}}] ++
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

  defp cpu do
    case :cpu_sup.util() do
      busy when is_number(busy) -> [{"system.cpu.utilization", "1", busy / 100, %{}}]
      _ -> []
    end
  end

  defp load(cores) do
    case :cpu_sup.avg1() do
      avg when is_integer(avg) ->
        [{"system.cpu.load_average.1m", "{thread}", avg / 256 / cores, %{}}]

      _ ->
        []
    end
  end

  defp memory do
    data = :memsup.get_system_memory_data()
    total = data[:total_memory] || data[:system_total_memory]
    free = data[:available_memory] || data[:free_memory]

    if is_integer(total) and is_integer(free),
      do: [
        {"system.memory.usage", "By", total - free, %{"system.memory.state" => "used"}},
        {"system.memory.usage", "By", free, %{"system.memory.state" => "free"}}
      ],
      else: []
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
      "host.name" => :inet.gethostname() |> elem(1) |> to_string(),
      "host.arch" => :erlang.system_info(:system_architecture) |> to_string(),
      "os.type" => Atom.to_string(os)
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
