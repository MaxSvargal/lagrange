defmodule Gatehouse.Budget do
  @moduledoc """
  The one resource budget test lanes, repeat runs, compiles and scans share,
  read from the machine at run time (`testing/FR-901`): how many units run
  at once and how many test cases each takes. CPU may be oversubscribed by
  half; memory never is.
  """

  @mb 1024 * 1024
  @gb 1024 * @mb
  @min_cases 4
  @db_pool 2
  @db_cost 512 * @mb
  @fallback %{"lane" => 2 * @gb, "compile" => 2 * @gb, "sobelow" => 1 * @gb, "step" => 1 * @gb}

  @type inputs :: %{
          cpus: pos_integer(),
          total: non_neg_integer() | nil,
          available: non_neg_integer() | nil,
          docker: %{memory: non_neg_integer(), cpus: pos_integer()} | nil,
          db_connections: pos_integer() | nil
        }
  @type plan :: %{units: pos_integer(), cases: pos_integer(), reason: String.t()}

  @doc "This machine's inputs: schedulers, free memory, the Docker VM and the test DB's connections."
  @spec inputs(keyword()) :: inputs()
  def inputs(opts \\ []) do
    %{
      cpus: System.schedulers_online(),
      total: total(),
      available: available(),
      docker: docker(),
      db_connections: Keyword.get(opts, :db_connections)
    }
  end

  @doc """
  The plan for `inputs`: `units` the smallest of the CPU bound (a case and
  a half per scheduler, at least #{@min_cases} cases a unit), the memory
  bound (`available` less `:reserve`, over `:cost` a unit), the Docker VM's
  memory bound and the DB bound (`db_connections` over #{@db_pool} a case),
  and `:want`; `cases` the case total spread over the units, two at
  least. `:units` pins the units and `:total` the case total.
  """
  @spec plan(inputs(), keyword()) :: plan()
  def plan(inputs, opts \\ []) do
    cost = Keyword.get(opts, :cost, @fallback["lane"])
    reserve = Keyword.get_lazy(opts, :reserve, fn -> reserve(inputs) end)
    total_cases = opts[:total] || total_cases(inputs)

    bounds =
      [
        {"cpu-bound", max(div(total_cases, @min_cases), 1),
         "#{inputs.cpus} schedulers, #{total_cases} cases at #{@min_cases}+ a lane"},
        inputs.available &&
          {"mem-bound", div(max(inputs.available - reserve, 0), cost),
           "#{gb(inputs.available)} free - #{gb(reserve)} reserve / #{gb(cost)} per lane"},
        inputs.docker &&
          {"docker-bound", div(inputs.docker.memory, @db_cost),
           "Docker VM #{gb(inputs.docker.memory)} / #{gb(@db_cost)} per lane"},
        opts[:want] && {"lane-bound", opts[:want], "#{opts[:want]} lanes to run"}
      ]
      |> Enum.filter(& &1)

    {bound, units, why} = Enum.min_by(bounds, &elem(&1, 1))

    {units, why} =
      if opts[:units], do: {opts[:units], "pinned"}, else: {max(units, 1), "#{bound}: #{why}"}

    cases = max(div(total_cases, units), 2)
    pinned = if opts[:total], do: ", pinned", else: ""

    %{
      units: units,
      cases: cases,
      reason: "lanes #{units} (#{why}), cases #{cases} each of #{total_cases}#{pinned}"
    }
  end

  defp total_cases(inputs) do
    cpu = div(inputs.cpus * 3, 2)
    if inputs.db_connections, do: min(cpu, div(inputs.db_connections, @db_pool)), else: cpu
  end

  @doc "The memory kept free: `GATEHOUSE_MEM_RESERVE` (MB), else a tenth of the machine, at least 2 GB."
  def reserve(inputs) do
    case Integer.parse(System.get_env("GATEHOUSE_MEM_RESERVE", "")) do
      {mb, ""} when mb >= 0 -> mb * @mb
      _ -> max(div(inputs[:total] || 0, 10), 2 * @gb)
    end
  end

  @doc "The bytes one unit of `kind` takes at its peak."
  def cost(kind), do: fallback(kind)

  defp fallback(kind), do: Map.get(@fallback, kind, @fallback["step"])

  @doc "Bytes free now: macOS free, inactive and speculative pages; Linux `MemAvailable`, or the cgroup's room when lower."
  @spec available() :: non_neg_integer() | nil
  def available do
    case :os.type() do
      {:unix, :darwin} -> vm_stat()
      {:unix, :linux} -> linux_available()
      _ -> nil
    end
  end

  defp total do
    case :os.type() do
      {:unix, :darwin} ->
        with {out, 0} <- cmd("sysctl", ["-n", "hw.memsize"]),
             {bytes, _} <- Integer.parse(out),
             do: bytes,
             else: (_ -> nil)

      {:unix, :linux} ->
        meminfo("MemTotal")

      _ ->
        nil
    end
  end

  defp vm_stat do
    with {out, 0} <- cmd("vm_stat", []),
         [_, size] <- Regex.run(~r/page size of (\d+) bytes/, out) do
      pages =
        for name <- ["Pages free", "Pages inactive", "Pages speculative"],
            [_, n] <- [Regex.run(~r/#{name}:\s+(\d+)/, out)],
            do: String.to_integer(n)

      Enum.sum(pages) * String.to_integer(size)
    else
      _ -> nil
    end
  end

  defp linux_available do
    available = meminfo("MemAvailable")

    cgroup =
      with {:ok, max} <- File.read("/sys/fs/cgroup/memory.max"),
           {max, _} <- Integer.parse(max),
           {:ok, current} <- File.read("/sys/fs/cgroup/memory.current"),
           {current, _} <- Integer.parse(current),
           do: max(max - current, 0),
           else: (_ -> nil)

    [available, cgroup] |> Enum.filter(& &1) |> Enum.min(fn -> nil end)
  end

  defp meminfo(key) do
    with {:ok, text} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^#{key}:\s+(\d+) kB/m, text),
         do: String.to_integer(kb) * 1024,
         else: (_ -> nil)
  end

  defp docker do
    with {out, 0} <- cmd("docker", ["info", "--format", "{{.MemTotal}} {{.NCPU}}"]),
         [memory, cpus] <- String.split(String.trim(out)),
         {memory, ""} <- Integer.parse(memory),
         {cpus, ""} <- Integer.parse(cpus) do
      %{memory: memory, cpus: cpus}
    else
      _ -> nil
    end
  end

  defp cmd(name, args) do
    if System.find_executable(name),
      do: System.cmd(name, args, stderr_to_stdout: true),
      else: {"", 127}
  rescue
    _ -> {"", 127}
  end

  defp gb(bytes), do: "#{Float.round(bytes / @gb, 1)} GB"
end
