defmodule Gatehouse.Budget do
  @moduledoc """
  The one resource budget test lanes, repeat runs, compiles and scans share,
  read from the machine at run time (`testing/FR-901`): how many units run
  at once and how many test cases each takes. Idle CPU, not the load
  average, sizes the CPU bound and may be oversubscribed by half; free
  memory sizes the memory bound and never is.
  """

  @mb 1024 * 1024
  @gb 1024 * @mb
  @min_cases 4
  @db_pool 2
  @db_cost 512 * @mb
  @fallback %{
    "lane" => 2 * @gb,
    "compile" => 2 * @gb,
    "sobelow" => 1 * @gb,
    "step" => 1 * @gb,
    "disk:lane" => 256 * @mb
  }

  @type inputs :: %{
          cpus: pos_integer(),
          idle: float() | nil,
          total: non_neg_integer() | nil,
          available: non_neg_integer() | nil,
          reserve: non_neg_integer(),
          disk: non_neg_integer() | nil,
          docker: %{memory: non_neg_integer(), cpus: pos_integer()} | nil,
          db_connections: pos_integer() | nil
        }
  @type plan :: %{
          units: pos_integer(),
          cases: pos_integer(),
          idle: pos_integer(),
          db_cases: pos_integer() | nil,
          reason: String.t()
        }

  defp disk do
    with {bytes, _volume} <- Gatehouse.Disk.reading(Gatehouse.Config.root()), do: bytes
  end

  @doc "This machine's inputs: schedulers, the idle share of the CPU, free memory, free disk, the Docker VM and the test DB's connections."
  @spec inputs(keyword()) :: inputs()
  def inputs(opts \\ []) do
    memory = memory()

    %{
      cpus: System.schedulers_online(),
      idle: idle(),
      total: total(),
      available: memory.available,
      reserve: memory.reserve,
      disk: disk(),
      docker: docker(),
      db_connections: Keyword.get(opts, :db_connections)
    }
  end

  @doc """
  The plan for `inputs`: `units` the smallest of the CPU bound (a case and
  a half per idle scheduler, at least #{@min_cases} cases a unit), the memory
  bound (`available` less `:reserve`, over `:cost` a unit), the disk bound
  (`disk` less `:disk_floor`, over `:disk_cost` a lane's build), the Docker
  VM's memory bound and the DB bound (`db_connections` over #{@db_pool} a case),
  and `:want`; `cases` the case total spread over the units, two at
  least. `:units` pins the units and `:total` the case total.
  """
  @spec plan(inputs(), keyword()) :: plan()
  def plan(inputs, opts \\ []) do
    cost = Keyword.get(opts, :cost, @fallback["lane"])
    reserve = Keyword.get_lazy(opts, :reserve, fn -> inputs[:reserve] || reserve(inputs) end)
    total_cases = opts[:total] || total_cases(inputs)

    bounds =
      [
        {"cpu-bound", max(div(total_cases, @min_cases), 1),
         "#{idle_cpus(inputs)} of #{inputs.cpus} schedulers idle, #{total_cases} cases at #{@min_cases}+ a lane"},
        inputs.available &&
          {"mem-bound", div(max(inputs.available - reserve, 0), cost),
           "#{gb(inputs.available)} free - #{gb(reserve)} reserve / #{gb(cost)} per lane"},
        disk_bound(inputs, opts),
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
      idle: idle_cpus(inputs),
      db_cases: inputs.db_connections && div(inputs.db_connections, @db_pool),
      reason: "lanes #{units} (#{why}), cases #{cases} each of #{total_cases}#{pinned}"
    }
  end

  defp disk_bound(%{disk: disk} = inputs, opts) when is_integer(disk) do
    floor =
      Keyword.get_lazy(opts, :disk_floor, fn ->
        Gatehouse.Disk.floor(:prepush, Gatehouse.Config.root())
      end)

    cost = Keyword.get_lazy(opts, :disk_cost, fn -> cost("disk:lane") end)

    if floor > 0 do
      {"disk-bound", div(max(inputs.disk - floor, 0), cost),
       "#{gb(inputs.disk)} free - #{gb(floor)} floor / #{gb(cost)} per lane"}
    end
  end

  defp disk_bound(_inputs, _opts), do: nil

  defp total_cases(inputs) do
    cpu = lane_cases(idle_cpus(inputs))
    if inputs.db_connections, do: min(cpu, div(inputs.db_connections, @db_pool)), else: cpu
  end

  @doc "The cases `idle` cores run: a case and a half a core, at least #{@min_cases} (`testing/FR-901`)."
  def lane_cases(idle), do: max(div(idle * 3, 2), @min_cases)

  defp idle_cpus(inputs) do
    case inputs[:idle] do
      idle when is_float(idle) -> max(round(inputs.cpus * idle), 1)
      _ -> inputs.cpus
    end
  end

  @doc """
  The `ERL_AFLAGS` words a VM of one seat gets (`testing/FR-1284`): `+S N:N`,
  N the online schedulers over `:seats` (1 when nil), over `:units` (1 when
  nil), rounded down and at least 2, then the busy-wait flags of
  `testing/FR-908`. `:setting` is `:share`, `:off` (no `+S`) or a positive
  integer that pins N; `:cpus` stands in for the online schedulers.
  """
  @spec vm_flags(keyword()) :: String.t()
  defdelegate vm_flags(opts \\ []), to: Gatehouse.Budget.Schedulers, as: :flags

  @doc false
  def child_env(current, units, opts \\ []) do
    flags = Gatehouse.Budget.Schedulers.merge(current, Keyword.put(opts, :units, units))

    [
      flags != Map.get(current, "ERL_AFLAGS", "") && {"ERL_AFLAGS", flags},
      units && Map.get(current, "MIX_OS_DEPS_COMPILE_PARTITION_COUNT", "") == "" &&
        {"MIX_OS_DEPS_COMPILE_PARTITION_COUNT", Integer.to_string(units)}
    ]
    |> Enum.filter(& &1)
  end

  @doc """
  Sets the OS env every child VM of this gate inherits: `+S N:N` for the
  seat's share and scheduler busy-wait off (`+sbwt none`, its dirty CPU and
  IO twins) in `ERL_AFLAGS`, and, given `units`, `MIX_OS_DEPS_COMPILE_PARTITION_COUNT`;
  a value already set stays (`testing/FR-1284`).
  """
  def export_child_env(units \\ nil),
    do: System.put_env(started_child_env(System.get_env(), units))

  # `child_env/3` over `env` with the `ERL_AFLAGS` this VM started with (`testing/FR-1284`).
  @doc false
  def started_child_env(env, units),
    do: child_env(Map.put(env, "ERL_AFLAGS", Gatehouse.Budget.Schedulers.started(env)), units)

  @doc "The memory kept free: `GATEHOUSE_MEM_RESERVE` (MB), else a tenth of `:total`, the machine's or a control group's limit, at least 2 GB."
  def reserve(inputs) do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_MEM_RESERVE") || "") do
      {mb, ""} when mb >= 0 -> mb * @mb
      _ -> max(div(inputs[:total] || 0, 10), 2 * @gb)
    end
  end

  @doc "The bytes one unit of `kind` takes at its peak: its `unit:<kind>` memory baseline row, else a fallback."
  def cost(kind) do
    case Gatehouse.Memory.accepted()["unit:#{kind}"] do
      mb when is_integer(mb) and mb > 0 -> mb * @mb
      _ -> fallback(kind)
    end
  end

  @doc """
  The free memory that binds a plan and the reserve kept out of it
  (`testing/FR-901`): of the machine and each limited group up the run's own
  control group, the one whose room less `reserve/1` of its own size is least.
  """
  @spec memory() :: %{available: non_neg_integer() | nil, reserve: non_neg_integer()}
  def memory do
    case :os.type() do
      {:unix, :linux} -> memory("/")
      _ -> %{available: available(), reserve: reserve(%{total: total()})}
    end
  end

  # Read under `root`. Public for its test, which reads a fake root.
  @doc false
  @spec memory(Path.t()) :: %{available: non_neg_integer() | nil, reserve: non_neg_integer()}
  def memory(root) do
    machine = %{room: meminfo(root, "MemAvailable"), limit: meminfo(root, "MemTotal")}
    levels = root |> cgroup_chain() |> Enum.flat_map(&level(root, &1))

    [machine | levels]
    |> Enum.filter(& &1.room)
    |> Enum.map(&%{available: &1.room, reserve: reserve(%{total: &1.limit})})
    |> Enum.min_by(&(&1.available - &1.reserve), fn ->
      %{available: nil, reserve: reserve(%{total: machine.limit})}
    end)
  end

  defp fallback(kind), do: Map.get(@fallback, kind, @fallback["step"])

  @doc """
  Bytes free now: macOS free, inactive and speculative pages; Linux
  `MemAvailable`, or the lowest room up the run's own control group when
  lower (`available/1`). A group's use leaves out its inactive file cache,
  which the kernel reclaims on demand.
  """
  @spec available() :: non_neg_integer() | nil
  def available do
    case :os.type() do
      {:unix, :darwin} -> vm_stat()
      {:unix, :linux} -> available("/")
      _ -> nil
    end
  end

  # Linux free memory read under `root` (`/` on the machine): the least of `MemAvailable`
  # and, for the run's own control group (`proc/self/cgroup`) and each ancestor, each
  # numeric `memory.high` or `memory.max` less that group's `memory.current` less its
  # `inactive_file` from `memory.stat` (`testing/FR-1242`). Without the unified hierarchy
  # it reads the root group alone. Public for its test, which reads a fake root.
  # ⚠️ Page cache is reclaimable, so `inactive_file` is not use; `active_file` stays
  # counted, and `memory.high` counts because the kernel throttles there.
  @doc false
  @spec available(Path.t()) :: non_neg_integer() | nil
  def available(root) do
    group = group(root)

    [meminfo(root, "MemAvailable"), group && group.room]
    |> Enum.filter(& &1)
    |> Enum.min(fn -> nil end)
  end

  # The memory of the group work runs in (`testing/FR-9330`), read under `root`: of `slice`, a slice
  # of the account's user manager, and its ancestors, or of the caller's own group and its ancestors
  # when `slice` is nil, holds the caller, or no user manager runs. `name`, `room` and `limit` are the
  # level with the least room, nil when no level has a numeric limit; `swap`, `pressure`, the text of
  # `memory.pressure`, `units`, the anonymous bytes of each service in it, and `waiting`, those of them that
  # run one VM, a `sleep` that polls and at most the shells and the client of a gate, are the work's own group.
  @doc false
  @spec group(Path.t(), String.t() | nil) ::
          %{
            name: String.t(),
            room: non_neg_integer(),
            limit: non_neg_integer(),
            swap: non_neg_integer(),
            pressure: String.t() | nil,
            units: [{String.t(), non_neg_integer()}],
            waiting: [String.t()]
          }
          | nil
  def group(root, slice \\ nil) do
    [own | _] = chain = cgroup_chain(root, slice)

    dir = cgroup_dir(root, own)

    chain
    |> Enum.flat_map(&level(root, &1))
    |> Enum.min_by(& &1.room, fn -> nil end)
    |> then(&(&1 && Map.merge(&1, group_use(root, dir))))
  end

  defp group_use(root, dir) do
    pressure =
      case File.read(Path.join(dir, "memory.pressure")) do
        {:ok, text} -> text
        _ -> nil
      end

    units =
      for unit <- ls(dir),
          String.ends_with?(unit, ".service"),
          do: {unit, stat(Path.join(dir, unit), "anon")}

    %{
      swap: List.first(bytes(dir, "memory.swap.current"), 0),
      pressure: pressure,
      units: units,
      waiting: for({unit, _} <- units, waits?(root, Path.join(dir, unit)), do: unit)
    }
  end

  @client ~w(erl_child_setup inet_gethost bash sh sleep flock ssh tee)

  defp waits?(root, dir) do
    pids =
      case File.read(Path.join(dir, "cgroup.procs")) do
        {:ok, text} -> String.split(text)
        _ -> []
      end

    names =
      for pid <- pids do
        case File.read(Path.join([root, "proc", pid, "comm"])) do
          {:ok, name} -> String.trim(name)
          _ -> nil
        end
      end

    "sleep" in names and Enum.reject(names, &(&1 in @client)) == ["beam.smp"]
  end

  @doc """
  The CPU microseconds the run's own control group has used (`cpu.stat`
  `usage_usec` under `root`), nil off Linux or without the unified
  hierarchy (`testing/FR-1242`).
  """
  @spec cpu_usage(Path.t()) :: non_neg_integer() | nil
  def cpu_usage(root \\ "/") do
    with {:unix, :linux} <- if(root == "/", do: :os.type(), else: {:unix, :linux}),
         [group | _] <- cgroup_chain(root),
         {:ok, text} <- File.read(Path.join([root, "sys/fs/cgroup", group, "cpu.stat"])),
         [_, usec] <- Regex.run(~r/^usage_usec (\d+)$/m, text),
         do: String.to_integer(usec),
         else: (_ -> nil)
  end

  @doc """
  Microseconds of CPU the rootless container engine's containers have used
  (`testing/FR-1246`): `usage_usec` of `user.slice` under the
  user manager the run's own group sits in, where the engine puts each
  container's scope, so a container that ended still counts. Nil off Linux
  or outside a user manager. Other units the user manager starts in its
  `user.slice` count too.
  """
  @spec container_cpu(Path.t()) :: non_neg_integer() | nil
  def container_cpu(root \\ "/") do
    with {:unix, :linux} <- if(root == "/", do: :os.type(), else: {:unix, :linux}),
         manager when is_binary(manager) <-
           Enum.find(
             cgroup_chain(root),
             &Regex.match?(~r/^user@\d+\.service$/, Path.basename(&1))
           ),
         path = Path.join([root, "sys/fs/cgroup", manager, "user.slice", "cpu.stat"]),
         {:ok, text} <- File.read(path),
         [_, usec] <- Regex.run(~r/^usage_usec (\d+)$/m, text),
         do: String.to_integer(usec),
         else: (_ -> nil)
  end

  @typedoc "A sampler's reading: the host's idle cores, with the cores a weighted group is owed when it is (`testing/FR-1312`)."
  @type reading :: non_neg_integer() | {non_neg_integer(), non_neg_integer()}

  # The CPU weights and use from the root's child down to the run's own control group
  # under `root` (`testing/FR-1312`): each level's `cpu.weight` and its siblings' weights
  # and `usage_usec`, with the run's own `usage_usec`. Nil when no such level carries a
  # `cpu.weight`. Public for its test, which reads a fake root.
  @doc false
  @spec cpu_sample(Path.t()) :: map() | nil
  def cpu_sample(root \\ "/") do
    [own | _] = chain = cgroup_chain(root)
    levels = chain |> Enum.reverse() |> Enum.drop(1) |> Enum.map(&cpu_level(root, &1))

    if Enum.any?(levels, & &1.weight),
      do: %{levels: levels, usage: usage(cgroup_dir(root, own))}
  end

  defp cpu_level(root, group) do
    dir = cgroup_dir(root, group)
    parent = Path.dirname(dir)

    siblings =
      for name <- ls(parent),
          name != Path.basename(dir),
          path = Path.join(parent, name),
          File.dir?(path),
          into: %{},
          do: {name, {weight(path), usage(path)}}

    %{weight: weight(dir), siblings: siblings}
  end

  defp cgroup_dir(root, group), do: Path.join([root, "sys/fs/cgroup", group])

  defp ls(dir) do
    case File.ls(dir) do
      {:ok, names} -> names
      {:error, _} -> []
    end
  end

  defp weight(dir) do
    case bytes(dir, "cpu.weight") do
      [weight] when weight > 0 -> weight
      _ -> nil
    end
  end

  defp usage(dir) do
    with {:ok, text} <- File.read(Path.join(dir, "cpu.stat")),
         [_, usec] <- Regex.run(~r/^usage_usec (\d+)$/m, text),
         do: String.to_integer(usec),
         else: (_ -> 0)
  end

  # The reading of `idle` host cores beside the samples `before` and `now`, `wall`
  # microseconds apart, on `cpus` cores (`testing/FR-1312`): `idle` alone without a weight,
  # else `{idle, owed}`, `owed` the run's share less the cores its own group used, rounded
  # down. Down each level the share is split by weight among the group and its siblings
  # that used CPU, a sibling below its weighted part keeping only what it used.
  @doc false
  @spec reading(non_neg_integer(), map() | nil, map() | nil, pos_integer(), pos_integer()) ::
          reading()
  def reading(idle, %{levels: l0, usage: u0}, %{levels: l1, usage: u1}, wall, cpus)
      when wall > 0 and length(l0) == length(l1) do
    share =
      l0
      |> Enum.zip(l1)
      |> Enum.reduce(cpus * 1.0, fn {was, now}, cores ->
        spread(cores, now.weight, busy(was, now, wall))
      end)

    {idle, max(floor(share - (u1 - u0) / wall), 0)}
  end

  def reading(idle, _before, _now, _wall, _cpus), do: idle

  @doc "The cores lanes admit by: the larger of a reading's two figures."
  @spec cores(reading() | nil) :: non_neg_integer() | nil
  def cores({idle, owed}), do: max(idle, owed)
  def cores(idle), do: idle

  defp busy(was, now, wall) do
    for {name, {weight, used}} <- now.siblings,
        weight,
        {_, before} <- [was.siblings[name]],
        cores = (used - before) / wall,
        cores > 0,
        do: {weight, cores}
  end

  defp spread(cores, nil, _busy), do: cores

  defp spread(cores, weight, busy) do
    total = weight + Enum.sum(Enum.map(busy, &elem(&1, 0)))
    fill(cores, weight, total, Enum.sort_by(busy, fn {w, used} -> used / w end))
  end

  defp fill(cores, weight, total, [{w, used} | rest]) when used < cores * w / total,
    do: fill(cores - used, weight, total - w, rest)

  defp fill(cores, weight, total, _busy), do: cores * weight / total

  defp cgroup_chain(root, slice \\ nil) do
    group =
      with {:ok, text} <- File.read(Path.join(root, "proc/self/cgroup")),
           [_, path] <- Regex.run(~r/^0::(\S+)$/m, text),
           do: path,
           else: (_ -> "/")

    (slice_group(root, group, slice) || group)
    |> Path.split()
    |> Enum.scan(&Path.join(&2, &1))
    |> Enum.reverse()
  end

  # ⚠️ The process that decides may run outside the slice, in a session or a system unit, so the
  # account's user manager is found by the uid. systemd nests `a-b.slice` in `a.slice`.
  defp slice_group(_root, _own, nil), do: nil

  defp slice_group(root, own, slice) do
    with false <- slice in Path.split(own),
         {:ok, text} <- File.read(Path.join(root, "proc/self/status")),
         [_, uid] <- Regex.run(~r/^Uid:\s+(\d+)/m, text),
         manager = "/user.slice/user-#{uid}.slice/user@#{uid}.service",
         true <- File.dir?(cgroup_dir(root, manager)) do
      [name | _] = String.split(slice, ".slice")
      nested = name |> String.split("-") |> Enum.scan(&(&2 <> "-" <> &1))
      Path.join([manager | Enum.map(nested, &(&1 <> ".slice"))])
    else
      _ -> nil
    end
  end

  defp level(root, group) do
    dir = cgroup_dir(root, group)
    limits = Enum.flat_map(["memory.high", "memory.max"], &bytes(dir, &1))

    with [_ | _] <- limits,
         [current] <- bytes(dir, "memory.current") do
      limit = Enum.min(limits)
      room = max(limit - max(current - stat(dir, "inactive_file"), 0), 0)
      [%{name: Path.basename(group), limit: limit, room: room}]
    else
      _ -> []
    end
  end

  defp stat(dir, key) do
    with {:ok, text} <- File.read(Path.join(dir, "memory.stat")),
         [_, value] <- Regex.run(~r/^#{key} (\d+)$/m, text),
         do: String.to_integer(value),
         else: (_ -> 0)
  end

  defp bytes(dir, file) do
    with {:ok, text} <- File.read(Path.join(dir, file)),
         {value, ""} <- Integer.parse(String.trim(text)),
         do: [value],
         else: (_ -> [])
  end

  defp idle do
    case :os.type() do
      {:unix, :darwin} -> top_idle()
      {:unix, :linux} -> stat_idle()
      _ -> nil
    end
  end

  defp top_idle do
    with {out, 0} <- cmd("top", ["-l", "2", "-n", "0", "-s", "1"]),
         [_ | _] = rows <- Regex.scan(~r/CPU usage:.*?([\d.]+)% idle/, out),
         [_, idle] <- List.last(rows),
         {idle, _} <- Float.parse(idle),
         do: idle / 100,
         else: (_ -> nil)
  end

  @doc """
  Starts a sampler of this machine's idle cores, linked to the caller, and
  returns a reader of the mean of its last `window:` readings (5), rounded,
  nil before the first (`testing/FR-1242`, `testing/FR-1305`). Linux reads
  `/proc/stat` twice 1 s apart, again and again, with the run's control
  group share over the same second, which the reader returns as
  `{idle, owed}` from the latest reading that carried one
  (`testing/FR-1312`); macOS the `top -l 2` reading every
  5 s. `sample:` (a function giving the idle share, 0.0 to 1.0, a
  `{share, owed}` pair, or nil) and `cadence:` (ms) stand in for them in
  tests. No reader call waits on a reading.
  """
  @spec idle_reader(pos_integer(), keyword()) :: (-> reading() | nil)
  def idle_reader(cpus \\ System.schedulers_online(), opts \\ []) do
    window = max(Keyword.get(opts, :window, 5), 1)

    {sample, cadence} =
      case opts[:sample] do
        nil -> os_sampler(cpus)
        sample -> {sample, Keyword.get(opts, :cadence, 1_000)}
      end

    # Slot 1 counts the readings; slot 2 holds the owed cores of the latest
    # reading, -1 without a weight; slots 3 to window + 2 hold the last idle
    # readings in milli-cores, a ring.
    ring = :atomics.new(window + 2, signed: true)
    :atomics.put(ring, 2, -1)
    spawn_link(fn -> sample(ring, window, cpus, sample, cadence) end)

    fn ->
      case min(:atomics.get(ring, 1), window) do
        0 ->
          nil

        n ->
          idle = round(Enum.sum(for i <- 3..(n + 2), do: :atomics.get(ring, i)) / n / 1000)

          case :atomics.get(ring, 2) do
            -1 -> idle
            owed -> {idle, owed}
          end
      end
    end
  end

  defp os_sampler(cpus) do
    case :os.type() do
      {:unix, :linux} -> {fn -> linux_sample(cpus) end, 1_000}
      {:unix, :darwin} -> {&top_idle/0, 5_000}
      _ -> {fn -> nil end, 5_000}
    end
  end

  defp sample(ring, window, cpus, sample, cadence) do
    began = System.monotonic_time(:millisecond)

    case sample.() do
      {idle, owed} when is_number(idle) -> put_reading(ring, window, cpus, idle, owed)
      idle when is_number(idle) -> put_reading(ring, window, cpus, idle, -1)
      _ -> :ok
    end

    Process.sleep(max(cadence - (System.monotonic_time(:millisecond) - began), 0))
    sample(ring, window, cpus, sample, cadence)
  end

  # ⚠️ The owed cores go in before the count moves, so a reader that sees the new reading
  # sees its share too.
  defp put_reading(ring, window, cpus, idle, owed) do
    count = :atomics.get(ring, 1)
    :atomics.put(ring, 2, owed)
    :atomics.put(ring, rem(count, window) + 3, round(cpus * idle * 1000))
    :atomics.add(ring, 1, 1)
  end

  defp linux_sample(cpus) do
    before = cpu_sample()
    began = System.monotonic_time(:microsecond)
    share = stat_idle(1_000)
    now = cpu_sample()
    wall = System.monotonic_time(:microsecond) - began

    case is_float(share) and reading(0, before, now, wall, cpus) do
      {0, owed} -> {share, owed}
      _ -> share
    end
  end

  defp stat_idle(gap \\ 250) do
    with {:ok, [idle0, all0]} <- stat(),
         :ok <- Process.sleep(gap),
         {:ok, [idle1, all1]} <- stat(),
         true <- all1 > all0,
         do: (idle1 - idle0) / (all1 - all0),
         else: (_ -> nil)
  end

  defp stat do
    with {:ok, text} <- File.read("/proc/stat"),
         ["cpu" | fields] <- text |> String.split("\n") |> hd() |> String.split() do
      ticks = Enum.map(fields, &String.to_integer/1)
      {:ok, [Enum.at(ticks, 3) + Enum.at(ticks, 4, 0), Enum.sum(ticks)]}
    else
      _ -> :error
    end
  end

  @doc """
  The memory this run's seat may hold, in bytes: the least of the machine's RAM and each
  numeric `memory.high` or `memory.max` up its own control group, read under `root`.
  """
  @spec share(Path.t()) :: non_neg_integer() | nil
  def share(root \\ "/") do
    limits =
      for group <- cgroup_chain(root),
          file <- ["memory.high", "memory.max"],
          value <- bytes(Path.join([root, "sys/fs/cgroup", group]), file),
          do: value

    Enum.min(Enum.filter([ram(root) | limits], & &1), fn -> nil end)
  end

  @doc "The machine's RAM in bytes read under `root`, or nil when it cannot be read."
  @spec ram(Path.t()) :: non_neg_integer() | nil
  def ram(root), do: if(root == "/", do: total(), else: meminfo(root, "MemTotal"))

  @doc "This machine's RAM in bytes, or nil when it cannot be read."
  def total do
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

  @doc """
  The peak resident bytes of OS process `pid`, its `VmHWM` read under `root`
  (`/` on the machine), nil off Linux or once it has exited
  (`testing/FR-1305`).
  """
  @spec peak_rss(pos_integer(), Path.t()) :: pos_integer() | nil
  def peak_rss(pid, root \\ "/") do
    with {:unix, :linux} <- if(root == "/", do: :os.type(), else: {:unix, :linux}),
         {:ok, text} <- File.read(Path.join([root, "proc", Integer.to_string(pid), "status"])),
         [_, kb] <- Regex.run(~r/^VmHWM:\s+(\d+) kB/m, text),
         do: String.to_integer(kb) * 1024,
         else: (_ -> nil)
  end

  defp meminfo(root \\ "/", key) do
    with {:ok, text} <- File.read(Path.join(root, "proc/meminfo")),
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
