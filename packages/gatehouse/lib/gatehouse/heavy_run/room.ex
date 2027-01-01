defmodule Gatehouse.HeavyRun.Room do
  @moduledoc """
  The one admission decision of a host for every start, a loop turn, a lane,
  a gate run and a heavy run (`testing/FR-9330`), and the host-wide waiting
  room its starts queue in by value (`testing/FR-9331`).

  `held/3` reads CPU pressure `some avg60` (for a gate run and a heavy run), the idle cores of the `cpu` line of
  `stat` between two readings (steal and IO wait busy), IO pressure `full
  avg60` (for a lane, a gate run and a heavy run, not a turn) and `MemAvailable` against the kind's
  cost, less the swap in use while memory pressure `some avg60` shows the host pages now,
  then the same of the group the work runs in: the room `Gatehouse.Budget.group/2` finds under the
  `memory.high` and `memory.max` of the kind's slice, whichever group this process is in, less the
  growth the units in that slice still owe (`testing/FR-12282`).
  `GATEHOUSE_PROC` (or the `:proc` override) names the directory read in
  place of `/proc`; a reading that is missing holds nothing.
  `GATEHOUSE_ROOM` names the waiting room in place of `/tmp/gatehouse-room`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Seat

  @cpu_bound 20.0
  @io_bound 10.0
  # An agent turn waits on its model, not the disk; its builds and tests run on seats that are
  # admitted on their own. Holding turns on IO pressure starved every loop on a loaded disk while
  # the seat runs that caused it kept going (178, 2026-12-20: loops silent 70 min at io full 44).
  # Lane prep copies a worktree once and then hands the disk to the lane's own seats; at the gate
  # bound of 10 it waited hours behind seat runs that are not IO-admitted (178, 2026-12-20: four
  # lane preps queued 70 min at io full 25), so it has its own, higher bound.
  @io_bounds %{"lane" => 35.0, "gate" => @io_bound, "heavy" => @io_bound}
  # Lane prep copies a build and compiles nothing: CPU pressure and busy cores never hold it, only
  # the disk and memory (178, 2026-12-21: lane preps queued 20-30 min at load 88 of 64 cores).
  @core_kinds ~w(turn gate heavy)
  # A turn waits on its model too, so it needs a free core and no more: pressure counts any task
  # that waits, on a host with cores to spare (178, 2026-12-29: turns held 33 min at pressure 27
  # with 14 of 64 cores idle, while the lanes that caused it kept starting).
  @cpu_kinds ~w(gate heavy)
  @reserve_mb 4096
  @paging_bound 5.0
  @poll_ms 5_000
  @costs %{
    "turn" => %{cores: 1, mb: 1536},
    "lane" => %{cores: 1, mb: 3072},
    "gate" => %{cores: 4, mb: 6144},
    "heavy" => %{cores: 8, mb: 8192}
  }
  # Where a kind's work runs, the slices of the loop_host role; a lane is prepared by the one who asks.
  @slices %{"turn" => "lagrange-runs.slice", "gate" => "heavy.slice", "heavy" => "heavy.slice"}
  # The units of the run slice that grow after their start, by kind: a loop and an answer are turns.
  @unit ~r/^(?:lagrange-(loop|answer|lane-gate)|(lane))-/
  @mb 1024 * 1024
  @stat_key {__MODULE__, :stat}

  @type rank :: {0..3, non_neg_integer()} | nil
  @type reading :: %{
          optional(:group) => group() | nil,
          cpu_some: float() | nil,
          io_full: float() | nil,
          idle: float() | nil,
          avail_mb: integer() | nil,
          swap_mb: integer() | nil,
          mem_some: float() | nil
        }
  @type group :: %{
          optional(:units) => [{String.t(), non_neg_integer()}],
          name: String.t(),
          room_mb: integer(),
          limit_mb: integer(),
          swap_mb: integer(),
          due_mb: non_neg_integer(),
          turn_mb: non_neg_integer(),
          mem_some: float() | nil
        }

  @doc "The kinds a start names and their cost in cores and MB."
  @spec costs() :: %{String.t() => %{cores: pos_integer(), mb: pos_integer()}}
  def costs, do: @costs

  @doc "The user slice the work of `kind` runs in, nil for the group of the one who asks."
  @spec slice(String.t()) :: String.t() | nil
  def slice(kind), do: @slices[kind]

  @doc """
  Why a start of `kind` does not fit `reading` on `cpus`, else nil.
  """
  @spec held(String.t(), reading() | nil, pos_integer()) :: String.t() | nil
  def held(kind, reading \\ nil, cpus \\ Seat.load_cpus())
  def held(kind, nil, cpus), do: held(kind, reading(kind), cpus)

  def held(kind, reading, cpus) do
    %{cores: cores, mb: mb} = Map.fetch!(@costs, kind)
    idle = reading.idle && Float.round(reading.idle * cpus, 1)
    swap = paging(reading.mem_some, reading.swap_mb)
    free = reading.avail_mb && reading.avail_mb - swap - @reserve_mb

    cond do
      kind in @cpu_kinds and at_or_over(reading.cpu_some, @cpu_bound) ->
        "cpu pressure #{reading.cpu_some} at or over #{@cpu_bound} (some avg60)"

      kind in @core_kinds and idle != nil and idle < cores ->
        "#{idle} idle cores of #{cpus}, steal and IO wait busy, under the #{cores} of a #{kind}"

      Map.has_key?(@io_bounds, kind) and at_or_over(reading.io_full, @io_bounds[kind]) ->
        "io pressure #{reading.io_full} at or over #{@io_bounds[kind]} (full avg60)"

      free != nil and free < mb ->
        "#{reading.avail_mb} MB available less #{paged(swap, reading.mem_some)}" <>
          "the reserve #{@reserve_mb} MB, under the #{mb} MB of a #{kind}"

      true ->
        group_held(kind, reading[:group])
    end
  end

  @doc """
  Why the memory limit of the group a start of `kind` runs in holds it, else nil: its free room less
  its own swap while it pages, a reserve of a tenth of the limit up to #{@reserve_mb} MB and the growth
  its units still owe is under the kind's MB, for a turn what a live one holds when that is more, or
  under half the limit of a group too small for the kind.
  """
  @spec group_held(String.t(), group() | nil) :: String.t() | nil
  def group_held(_kind, nil), do: nil

  def group_held(kind, group) do
    if fits(kind, group) == 0 do
      "#{group.name} has #{group.room_mb} MB of its #{group.limit_mb} MB memory limit free " <>
        "less #{paged(paging(group), group.mem_some)}the reserve #{reserve(group.limit_mb)} MB " <>
        "and #{group.due_mb} MB still due to admitted runs, under the #{need(kind, group)} MB of a #{kind}"
    end
  end

  @doc "How many starts of `kind` the free memory of the group they run in pays for, nil without a limit."
  @spec fits(String.t(), group() | nil) :: non_neg_integer() | nil
  def fits(_kind, nil), do: nil

  def fits(kind, group),
    do:
      div(
        max(group.room_mb - paging(group) - reserve(group.limit_mb) - group.due_mb, 0),
        need(kind, group)
      )

  defp need(kind, group) do
    mb = if kind == "turn", do: group.turn_mb, else: @costs[kind].mb
    mb |> min(div(group.limit_mb, 2)) |> max(1)
  end

  # The memory a run of each kind grows to is the median of what the live ones hold, for a turn its
  # cost at least; each run under it lacks the rest. A unit that holds nothing has ended.
  defp growth(units, waiting, reserve) do
    held =
      for {name, bytes} <- units,
          bytes > 0,
          [_ | kind] <- [Regex.run(@unit, name)],
          do: {kind(List.last(kind)), {div(bytes, @mb), name in waiting}}

    held = held |> Enum.group_by(&elem(&1, 0), &elem(&1, 1)) |> Map.put_new("turn", [])

    peaks =
      Map.new(held, fn {kind, runs} ->
        {kind, peak(kind, runs |> Enum.map(&elem(&1, 0)) |> Enum.sort())}
      end)

    due = for {kind, runs} <- held, do: due(kind, peaks[kind], runs, reserve)
    %{due_mb: Enum.sum(due), turn_mb: peaks["turn"]}
  end

  # A turn that starts asks for room itself, so one that waits owes nothing, and a kind owes its
  # largest shortfalls, one more of them than it has units at that memory, or all of them less the
  # reserve.
  defp due(kind, peak, runs, reserve) do
    low = for {mb, waits} <- runs, mb < peak, do: {peak - mb, kind == "turn" and waits}
    short = for({mb, false} <- low, do: mb) |> Enum.sort(:desc)
    at_once = Enum.take(short, 1 + length(runs) - length(low))
    max(Enum.sum(at_once), Enum.sum(short) - reserve)
  end

  defp kind(name) when name in ~w(loop answer), do: "turn"
  defp kind(name), do: name

  defp peak("turn", mbs), do: max(median(mbs), @costs["turn"].mb)
  defp peak(_kind, mbs), do: median(mbs)

  defp median(mbs), do: Enum.at(mbs, div(length(mbs), 2), 0)

  defp reserve(limit_mb), do: min(@reserve_mb, div(limit_mb, 10))

  @doc "This host's memory pressure `some avg60`, nil when it cannot be read."
  @spec memory_pressure() :: float() | nil
  def memory_pressure, do: pressure(read(proc(), "pressure/memory"), "some")

  @doc "Whether the memory pressure `some` shows the host pages now; one that cannot be read does."
  @spec pages?(float() | nil) :: boolean()
  def pages?(some), do: some == nil or at_or_over(some, @paging_bound)

  defp paging(group), do: paging(group.mem_some, group.swap_mb)
  defp paging(some, swap), do: if(at_or_over(some, @paging_bound), do: swap || 0, else: 0)

  @doc "The memory of the group a start of `kind` runs in, nil without a numeric limit."
  @spec group(String.t()) :: group() | nil
  def group(kind) do
    with %{} = group <- Gatehouse.Budget.group(Path.dirname(proc()), slice(kind)) do
      limit = div(group.limit, @mb)

      Map.merge(growth(group.units, group.waiting, reserve(limit)), %{
        name: group.name,
        room_mb: div(group.room, @mb),
        limit_mb: limit,
        swap_mb: div(group.swap, @mb),
        units: for({unit, bytes} <- group.units, do: {Path.rootname(unit), div(bytes, @mb)}),
        mem_some: pressure(group.pressure, "some")
      })
    end
  end

  defp paged(0, _mem_some), do: ""

  defp paged(swap, mem_some),
    do: "#{swap} MB of swap in use at memory pressure #{mem_some} (some avg60) and "

  defp at_or_over(value, bound), do: is_number(value) and value >= bound

  @doc """
  The host's reading for a start of `kind`, with its `group/1`; the idle
  share is taken since this process's previous reading, else over one second.
  """
  @spec reading(String.t()) :: reading()
  def reading(kind \\ "turn") do
    proc = proc()
    {avail, swap} = memory(read(proc, "meminfo"))

    %{
      cpu_some: pressure(read(proc, "pressure/cpu"), "some"),
      io_full: pressure(read(proc, "pressure/io"), "full"),
      idle: idle(proc),
      avail_mb: avail,
      swap_mb: swap,
      mem_some: pressure(read(proc, "pressure/memory"), "some"),
      group: group(kind)
    }
  end

  @doc "Whether the host, or the caller's own memory group, stalls on CPU or memory now."
  @spec stalled?() :: boolean()
  def stalled? do
    proc = proc()
    group = Gatehouse.Budget.group(Path.dirname(proc))

    at_or_over(pressure(read(proc, "pressure/cpu"), "some"), @cpu_bound) or
      at_or_over(pressure(read(proc, "pressure/memory"), "some"), @paging_bound) or
      at_or_over(group && pressure(group.pressure, "some"), @paging_bound)
  end

  defp proc,
    do: Gatehouse.Config.override(:proc) || Gatehouse.Config.env("GATEHOUSE_PROC") || "/proc"

  defp read(proc, name) do
    case File.read(Path.join(proc, name)) do
      {:ok, text} -> text
      _ -> nil
    end
  end

  @doc "The `avg60` of the `line` (`some` or `full`) of a pressure file's text, or nil."
  @spec pressure(String.t() | nil, String.t()) :: float() | nil
  def pressure(nil, _line), do: nil

  def pressure(text, line) do
    case Regex.run(~r/^#{line} .*avg60=([\d.]+)/m, text) do
      [_, value] -> String.to_float(value)
      _ -> nil
    end
  end

  @doc """
  The share of the `cpu` ticks between the `stat` texts `before` and
  `later` spent idle; steal and IO wait are busy. Nil without two readings
  or ticks between them.
  """
  @spec idle_share(String.t() | nil, String.t() | nil) :: float() | nil
  def idle_share(before, later) do
    with [_, _, _, i1 | _] = t1 <- cpu(later),
         [_, _, _, i0 | _] = t0 <- cpu(before),
         total when total > 0 <- Enum.sum(Enum.take(t1, 8)) - Enum.sum(Enum.take(t0, 8)) do
      (i1 - i0) / total
    else
      _ -> nil
    end
  end

  @doc "The host's CPU ticks since boot and those stolen from it, nil where steal is not counted."
  @spec ticks() :: {integer(), integer()} | nil
  def ticks do
    with [_, _, _, _, _, _, _, stolen | _] = times <- cpu(read(proc(), "stat")),
         do: {times |> Enum.take(8) |> Enum.sum(), stolen},
         else: (_ -> nil)
  end

  defp cpu(nil), do: nil

  defp cpu(text) do
    case Regex.run(~r/^cpu\s+(.*)$/m, text) do
      [_, fields] -> fields |> String.split() |> Enum.map(&String.to_integer/1)
      _ -> nil
    end
  end

  defp idle(proc) do
    with later when is_binary(later) <- read(proc, "stat") do
      before =
        Process.get(@stat_key) ||
          (
            Process.sleep(1_000)
            later
          )

      later = if before == later, do: read(proc, "stat"), else: later
      Process.put(@stat_key, later)
      idle_share(before, later)
    end
  end

  defp memory(nil), do: {nil, nil}

  defp memory(text) do
    kb = fn key ->
      case Regex.run(~r/^#{key}:\s+(\d+) kB/m, text) do
        [_, n] -> div(String.to_integer(n), 1024)
        _ -> nil
      end
    end

    swap = if kb.("SwapTotal") && kb.("SwapFree"), do: kb.("SwapTotal") - kb.("SwapFree")
    {kb.("MemAvailable"), swap}
  end

  @doc """
  A start's rank in the waiting room: class 0 a landing or a fix of a red
  main or a broken loop, 1 a change other changes wait on, 2 product work by
  its roadmap `priority`, 3 the rest; nil, a deferred or held change, takes
  no place.
  """
  @spec rank_line(rank()) :: String.t()
  def rank_line({class, order}), do: "#{class}-#{String.pad_leading("#{order}", 6, "0")}"

  @doc """
  Waits in the waiting room until the start of `kind` at `rank` is the
  best-ranked live waiter, first come first among equals, and `held/3` lets
  it in; `:ok`, or `{:error, reason}` for a rank of nil. `notify` is called
  with each new reason it waits on. `:reading` replaces the host's reading,
  `:sleep` the pause between looks.
  """
  @spec wait(String.t(), rank(), keyword()) :: :ok | {:error, String.t()}
  def wait(kind, rank, opts \\ [])
  def wait(_kind, nil, _opts), do: {:error, "a deferred or held change takes no place"}

  def wait(kind, rank, opts) do
    dir = dir()
    File.mkdir_p!(dir)
    File.chmod(dir, 0o1777)
    name = "#{rank_line(rank)}-#{System.os_time(:microsecond)}-#{System.pid()}"
    path = Path.join(dir, name)
    File.write!(path, kind)

    try do
      look(kind, name, opts, nil)
    after
      File.rm(path)
    end
  end

  defp look(kind, name, opts, said) do
    reason =
      case live(dir()) do
        [^name | _] -> held(kind, opts[:reading])
        [first | _] -> "behind #{first}"
      end

    if reason do
      if reason != said,
        do: Keyword.get(opts, :notify, &IO.puts(:stderr, "waiting: " <> &1)).(reason)

      Keyword.get(opts, :sleep, &Process.sleep/1).(@poll_ms)
      look(kind, name, opts, reason)
    else
      :ok
    end
  end

  @doc """
  Whether a start of `kind` at `rank` that does not wait in the room may
  start now: nil, or why not; a live waiter of a better rank goes first.
  """
  @spec check(String.t(), rank(), keyword()) :: String.t() | nil
  def check(kind, rank, opts \\ [])
  def check(_kind, nil, _opts), do: "a deferred or held change takes no place"

  def check(kind, rank, opts) do
    mine = rank_line(rank)

    case Enum.find(live(dir()), &(binary_part(&1, 0, byte_size(mine)) < mine)) do
      nil -> held(kind, opts[:reading])
      better -> "behind #{better}"
    end
  end

  defp dir,
    do:
      Gatehouse.Config.override(:room) || Gatehouse.Config.env("GATEHOUSE_ROOM") ||
        "/tmp/gatehouse-room"

  defp live(dir) do
    case File.ls(dir) do
      {:ok, names} ->
        {live, dead} = Enum.split_with(names, &alive?/1)
        Enum.each(dead, &File.rm(Path.join(dir, &1)))
        Enum.sort(live)

      _ ->
        []
    end
  end

  defp alive?(name) do
    pid = name |> String.split("-") |> List.last()

    if :os.type() == {:unix, :linux},
      do: File.exists?("/proc/" <> pid),
      else: Gatehouse.HeavyRun.Records.alive?(pid)
  end
end
