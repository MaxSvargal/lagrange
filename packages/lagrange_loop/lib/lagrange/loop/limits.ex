defmodule Lagrange.Loop.Limits do
  @moduledoc """
  The machine's limit of loops at once (`coding-loop/FR-012`), which the
  watch obeys before it starts a loop (`coding-loop/FR-016`). An unset
  limit defaults to the smaller of the cores and the memory runs may hold
  over the profile's `run_memory` (`coding-loop/FR-321`): the `MemoryMax`
  of `lagrange-runs.slice` when the user manager gives one in bytes, else
  the host's memory.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.HeavyRun
  alias Lagrange.Loop.Store.{Event, Item, Loop, Setting}

  @slice HeavyRun.Room.slice("turn")
  @run_memory 2 * 1024 * 1024 * 1024
  @floor_mb 8192
  @limit_wait "the machine's limit of "
  @share_wait "waiting: share "
  @listed ~w(--user list-units --plain --no-legend --state=active,activating,deactivating,reloading --type=service,scope)
  @shown ~w(--user show -p Id -p Slice -p ExecStart)

  @doc "The user slice run and gate units live in (`deployment/FR-349`)."
  @spec slice() :: String.t()
  def slice, do: @slice

  @doc """
  The `systemd-run` arguments of a unit in the run slice; its score makes the
  kernel end a run by its size, before a watch or a database (`deployment/FR-9391`).
  """
  @spec unit_args() :: [String.t()]
  def unit_args, do: ["--slice", @slice, "-p", "OOMScoreAdjust=500"]

  @doc "The limit of turns at once, or `nil` when none is set."
  @spec turns() :: pos_integer() | nil
  def turns do
    case Ash.get(Setting, "turns") do
      {:ok, %{value: v}} when is_binary(v) -> String.to_integer(v)
      _ -> nil
    end
  end

  @doc """
  The limit the watch obeys: the one set, else `default/1` with `:cores`
  (default the online schedulers), `:run_memory` and the memory read from
  the run slice through the `systemctl` on `:path`, else `:total` (default
  the host's memory).
  """
  @spec limit(keyword()) :: pos_integer()
  def limit(opts \\ []) do
    turns() ||
      default(
        cores: Keyword.get_lazy(opts, :cores, &System.schedulers_online/0),
        memory: slice_memory(opts[:path]) || Keyword.get_lazy(opts, :total, &total_memory/0),
        run_memory: opts[:run_memory]
      )
  end

  @doc """
  Why the host's memory holds every new turn back (`coding-loop/FR-10147`), or `nil`: MemAvailable
  under `:floor_mb` (8192), or over `:swap_pages` (256) pages swapped in one second (`:swapped`,
  a function, reads them) while MemAvailable is under twice the floor, or the room the run slice's own memory limit leaves
  is under a turn's (`Gatehouse.HeavyRun.Room.group_held/2`). `:meminfo` is the file read;
  one that cannot be read holds nothing. `:group` stands for `Gatehouse.HeavyRun.Room.group/1`.
  """
  @spec memory_hold(keyword()) :: String.t() | nil
  def memory_hold(opts \\ []),
    do: host_hold(opts) || HeavyRun.Room.group_held("turn", run_group(opts))

  @doc "The units of the run slice that each hold more anonymous memory than the floor of `memory_hold/1`, with their MB."
  @spec large_units(keyword()) :: [{String.t(), pos_integer()}]
  def large_units(opts) do
    units = (run_group(opts) || %{})[:units] || []
    Enum.filter(units, fn {_unit, mb} -> mb > Keyword.get(opts, :floor_mb, @floor_mb) end)
  end

  @doc false
  def run_group(opts) do
    Keyword.get_lazy(opts, :group, fn ->
      if Lagrange.Loop.Config.room() == :on, do: HeavyRun.Room.group("turn")
    end)
  end

  defp host_hold(opts) do
    floor = Keyword.get(opts, :floor_mb, @floor_mb)
    bound = Keyword.get(opts, :swap_pages, 256)
    read = Keyword.get(opts, :swapped, fn -> Lagrange.Loop.Room.swapped(~w(pswpin pswpout)) end)

    with {:ok, text} <- File.read(opts[:meminfo] || "/proc/meminfo"),
         %{"MemAvailable" => kb} <- meminfo(text) do
      available = div(kb, 1024)

      cond do
        available < floor ->
          "MemAvailable #{available} MB under the floor #{floor} MB"

        available < 2 * floor ->
          swap_hold(read.(), bound, "MemAvailable #{available} MB under #{2 * floor} MB")

        true ->
          nil
      end
    else
      _ -> nil
    end
  end

  defp swap_hold(pages, bound, short) when pages > bound,
    do: "#{pages} pages swapped in 1 s, over the bound #{bound}, with #{short}"

  defp swap_hold(_pages, _bound, _short), do: nil

  @doc """
  The limit `limit` while `memory_hold/1` holds: no slot beyond the `flight` already running, else no
  more than the turns the run slice's free memory pays for beside them.
  """
  @spec under_memory(non_neg_integer(), non_neg_integer(), keyword()) :: non_neg_integer()
  def under_memory(limit, flight, opts \\ []),
    do: min(limit, flight + if(memory_hold(opts), do: 0, else: run_fits(opts) || limit))

  defp run_fits(opts), do: HeavyRun.Room.fits("turn", run_group(opts))

  defp meminfo(text) do
    for [_, key, kb] <- Regex.scan(~r/^(\w+):\s+(\d+) kB$/m, text),
        into: %{},
        do: {key, String.to_integer(kb)}
  end

  @doc "The smaller of `:cores` and `:memory` over `:run_memory`, at least 1; `:cores` with no memory."
  @spec default(keyword()) :: pos_integer()
  def default(opts) do
    cores = Keyword.fetch!(opts, :cores)

    case opts[:memory] do
      memory when is_integer(memory) ->
        max(min(cores, div(memory, opts[:run_memory] || @run_memory)), 1)

      _ ->
        cores
    end
  end

  @doc """
  The host's 5-minute load average (`coding-loop/FR-431`): the second field
  of `/proc/loadavg`, else of `sysctl -n vm.loadavg`; `nil` when neither
  reads. `:loadavg` is the file and `:path` where `sysctl` is found.
  """
  @spec load(keyword()) :: float() | nil
  def load(opts \\ []) do
    with {:ok, text} <- File.read(opts[:loadavg] || "/proc/loadavg"),
         [_, five | _] <- String.split(text),
         {load, ""} <- Float.parse(five) do
      load
    else
      _ -> sysctl_load(opts[:path])
    end
  end

  defp sysctl_load(path) do
    exe =
      if path,
        do: :os.find_executable(~c"sysctl", String.to_charlist(path)),
        else: :os.find_executable(~c"sysctl")

    with true <- is_list(exe),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd(List.to_string(exe), ["-n", "vm.loadavg"],
             stderr_to_stdout: true,
             deadline: 10_000
           ),
         [_, five | _] <- out |> String.replace(["{", "}"], "") |> String.split(),
         {load, ""} <- Float.parse(five) do
      load
    else
      _ -> nil
    end
  end

  @doc "The wait bound defaults to the resolved turn limit (coding-loop/FR-724)."
  def gate_waits({config, turns}), do: config[:gate_waits] || turns

  @doc false
  def waiting_units([]), do: 0

  def waiting_units(owners) do
    Loop
    |> Ash.Query.filter(owner in ^owners and is_nil(outcome) and phase in [:gate, :wait])
    |> Ash.Query.select([:owner])
    |> Ash.read!()
    |> MapSet.new(& &1.owner)
    |> MapSet.size()
  end

  @doc "The live loops among `owners` whose gate runs on a remote seat (coding-loop/FR-10185)."
  @spec remote_units([String.t()]) :: non_neg_integer()
  def remote_units([]), do: 0

  def remote_units(owners) do
    Loop
    |> Ash.Query.filter(owner in ^owners and is_nil(outcome) and phase == :remote)
    |> Ash.count!()
  end

  @doc false
  def memory_slots(path, cost) do
    if bytes = slice_memory(path) || total_memory() do
      max(div(bytes, cost || @run_memory), 1)
    end
  end

  @doc """
  The slots the run slice's measured memory leaves (`coding-loop/FR-10184`): the
  `flight` running plus the slice's headroom, `MemoryMax` less `MemoryCurrent`,
  over the larger of a running unit's mean use and `cost`; nil when nothing runs or
  the user manager on `path` gives no bound in bytes.
  """
  @spec slice_slots(String.t() | nil, non_neg_integer(), pos_integer() | nil) ::
          non_neg_integer() | nil
  def slice_slots(path, flight, cost) when flight > 0 do
    with bound when is_integer(bound) <- slice_memory(path),
         used when is_integer(used) <- slice_memory(path, "MemoryCurrent") do
      flight + div(max(bound - used, 0), max(div(used, flight), cost || @run_memory))
    end
  end

  def slice_slots(_path, _flight, _cost), do: nil

  defp slice_memory(path, property \\ "MemoryMax")
  defp slice_memory(nil, _property), do: nil

  defp slice_memory(path, property) do
    with exe when is_list(exe) <- :os.find_executable(~c"systemctl", String.to_charlist(path)),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd(
             List.to_string(exe),
             ["--user", "show", @slice, "-p", property, "--value"],
             deadline: 10_000,
             stderr_to_stdout: true
           ),
         bytes when is_integer(bytes) <- bytes(out) do
      bytes
    else
      _ -> nil
    end
  end

  defp total_memory do
    with {:ok, info} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^MemTotal:\s+(\d+) kB$/m, info) do
      String.to_integer(kb) * 1024
    else
      _ ->
        case Lagrange.Loop.Spawn.cmd("sysctl", ["-n", "hw.memsize"],
               stderr_to_stdout: true,
               deadline: 10_000
             ) do
          {out, 0} -> bytes(out)
          _ -> nil
        end
    end
  rescue
    ErlangError -> nil
  end

  defp bytes(text) do
    case Integer.parse(String.trim(text)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  @doc """
  The other repositories of the loop database that hold or want a slot
  (`coding-loop/FR-522`), by repository root: `running`, their loops with no
  outcome, and `waiting`, whether their watch's last tick left a change
  waiting on the limit or on its share.
  """
  @spec holders(Path.t()) :: %{Path.t() => %{running: non_neg_integer(), waiting: boolean()}}
  def holders(root) do
    running =
      Loop
      |> Ash.Query.filter(repo_root != ^root and is_nil(outcome))
      |> Ash.read!()
      |> Enum.frequencies_by(& &1.repo_root)

    waiting =
      Item
      |> Ash.Query.filter(
        repo_root != ^root and kind == "wait" and is_nil(closed_at) and
          (contains(reason, @limit_wait) or contains(reason, @share_wait))
      )
      |> Ash.read!()
      |> MapSet.new(& &1.repo_root)

    for repo <- Enum.uniq(Map.keys(running) ++ MapSet.to_list(waiting)), into: %{} do
      {repo, %{running: Map.get(running, repo, 0), waiting: MapSet.member?(waiting, repo)}}
    end
  end

  @doc """
  The host profile's `order` (`coding-loop/FR-1918`) applied to `holders`
  from `root`: `ahead`, the repositories listed before `root` that wait for
  a slot, and `behind`, every repository listed after it. A repository the
  order does not name comes after every one it names.
  """
  @spec order(Path.t(), map(), [String.t()]) :: %{ahead: [Path.t()], behind: [Path.t()]}
  def order(root, holders, order) do
    rank = fn repo -> Enum.find_index(order, &(&1 == Path.basename(repo))) || length(order) end
    mine = rank.(root)

    %{
      ahead: for({repo, %{waiting: true}} <- holders, rank.(repo) < mine, do: repo),
      behind: for({repo, _} <- holders, rank.(repo) > mine, do: repo)
    }
  end

  @doc "The wait line of a repository behind `ahead`, repositories the order serves first."
  @spec behind_wait([Path.t()]) :: String.t()
  def behind_wait(ahead),
    do:
      "waiting behind #{Enum.map_join(ahead, ", ", &Path.basename/1)}, first in the host's order"

  @doc """
  The wait line at the machine's limit, naming the runs in flight by kind
  (`coding-loop/FR-552`) when `kinds`, `%{kind => count}`, has any.
  """
  @spec limit_wait(pos_integer(), %{String.t() => non_neg_integer()}) :: String.t()
  def limit_wait(limit, kinds \\ %{}) do
    case kinds
         |> Enum.filter(fn {_kind, n} -> n > 0 end)
         |> Enum.sort_by(fn {k, n} -> {-n, k} end) do
      [] ->
        "#{@limit_wait}#{limit} loops at once"

      held ->
        named = Enum.map_join(held, ", ", fn {kind, n} -> "#{n} #{kind}" end)
        total = held |> Enum.map(&elem(&1, 1)) |> Enum.sum()
        "#{@limit_wait}#{limit} loops at once: #{total} of #{limit} in flight: #{named}"
    end
  end

  @doc """
  The run units in flight on the host (`coding-loop/FR-552`), by unit name
  with its kind: every active service or scope unit of the user manager,
  its `systemctl` found on `path`, in the run slice, and every other active
  `lagrange-loop-` or `lagrange-gate-` unit whose `ExecStart` is not a
  watch's, each once. `%{}` when the user manager does not answer.
  """
  @spec in_flight(Path.t() | nil) :: %{String.t() => String.t()}
  def in_flight(nil), do: %{}

  def in_flight(path) do
    case systemctl(path, @listed) do
      {:ok, out} ->
        units =
          for line <- String.split(out, "\n"),
              [unit | _] <- [String.split(line)],
              Path.extname(unit) in [".service", ".scope"],
              uniq: true,
              do: unit

        shown =
          case units != [] && systemctl(path, @shown ++ units) do
            {:ok, text} -> properties(text)
            _ -> %{}
          end

        for unit <- units,
            name = Path.rootname(unit),
            counts?(name, Map.get(shown, unit, %{})),
            into: %{},
            do: {name, kind(name)}

      {:error, _} ->
        %{}
    end
  end

  @doc "The kind a run unit named `name` counts as in the wait line (`coding-loop/FR-552`)."
  @spec kind(String.t()) :: String.t()
  def kind(name) do
    cond do
      name =~ ~r/^lagrange-loop-[0-9a-f]{8}$/ -> "loop"
      String.starts_with?(name, "lagrange-gate-") -> "gate"
      match?("lagrange-loop-" <> _, name) -> name |> String.split("-") |> Enum.at(2)
      true -> "other"
    end
  end

  @doc "Whether the user manager answers through the `systemctl` and `systemd-run` on `path`."
  @spec managed?(Path.t()) :: boolean()
  def managed?(path) do
    :os.find_executable(~c"systemd-run", String.to_charlist(path)) != false and
      match?({:ok, _}, systemctl(path, ~w(--user show -p Version --value)))
  end

  @doc """
  The free slots of the limit for a run started outside the watch
  (`coding-loop/FR-553`): `{free, line}`, the limit (`:run_memory` as
  `limit/1`) less the run units of `in_flight/1`, with the wait line of
  `limit_wait/2`; `nil` when the user manager on `path` does not answer.
  """
  @spec room(Path.t(), keyword()) :: {non_neg_integer(), String.t()} | nil
  def room(path, opts \\ []) do
    if managed?(path) do
      limit = limit(path: path, run_memory: opts[:run_memory])
      kinds = path |> in_flight() |> Map.values() |> Enum.frequencies()
      {max(limit - Enum.sum(Map.values(kinds)), 0), limit_wait(limit, kinds)}
    end
  end

  @doc """
  Waits for a slot for the unit `unit` a run started outside the watch
  takes (`coding-loop/FR-553`). With no room it says `queued:` and the wait
  line through `:say`, records a `run_queued` event of `root`, and reads the
  room again every `:every` milliseconds; a read with room starts the
  waiters of this host oldest first. With `:no_wait` it returns `:full`
  after the line instead of waiting. `:ok` once a slot is free, or at once
  when the user manager on `:path` does not answer.
  """
  @spec await_room(Path.t(), String.t(), keyword()) :: :ok | :full
  def await_room(root, unit, opts) do
    case room(opts[:path], opts) do
      nil ->
        :ok

      {free, _line} when free > 0 ->
        if queued(nil) == [], do: :ok, else: queue(root, unit, opts, nil)

      {0, line} ->
        opts[:say].("queued: " <> line)
        if opts[:no_wait], do: :full, else: queue(root, unit, opts, line)
    end
  end

  defp queue(root, unit, opts, line) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "run_queued",
        data: %{"unit" => unit, "pid" => System.pid(), "host" => host()}
      },
      action: :record
    )

    queued_wait(root, unit, opts, line)
  end

  defp queued_wait(root, unit, opts, said) do
    {free, line} = room(opts[:path], opts) || {1, said}
    ahead = Enum.find_index(queued(unit), &(&1 == unit)) || 0

    if free > ahead do
      Ash.create!(Event, %{repo_root: root, kind: "run_dequeued", data: %{"unit" => unit}},
        action: :record
      )

      :ok
    else
      if line != said, do: opts[:say].("queued: " <> line)
      Process.sleep(opts[:every] || 10_000)
      queued_wait(root, unit, opts, line)
    end
  end

  # The units of this host that still wait for a slot, oldest first: a
  # `run_queued` event with no `run_dequeued` of its unit, whose process
  # lives, `mine` counted whatever its process.
  defp queued(mine) do
    since = DateTime.add(DateTime.utc_now(), -1, :day)

    events =
      Event
      |> Ash.Query.filter(kind in ["run_queued", "run_dequeued"] and inserted_at > ^since)
      |> Ash.Query.sort(seq: :asc)
      |> Ash.read!()

    done = for e <- events, e.kind == "run_dequeued", into: MapSet.new(), do: e.data["unit"]

    for e <- events,
        e.kind == "run_queued",
        e.data["host"] == host(),
        unit = e.data["unit"],
        not MapSet.member?(done, unit),
        unit == mine or alive?(e.data["pid"]),
        uniq: true,
        do: unit
  end

  defp alive?(pid) when is_binary(pid),
    do:
      match?(
        {_, 0},
        Lagrange.Loop.Spawn.cmd("kill", ["-0", pid], stderr_to_stdout: true, deadline: 10_000)
      )

  defp alive?(_pid), do: false

  defp host do
    {:ok, name} = :inet.gethostname()
    List.to_string(name)
  end

  defp counts?(name, props) do
    watch? = String.contains?(Map.get(props, "ExecStart", ""), "lagrange.loop watch")
    named? = String.starts_with?(name, ["lagrange-loop-", "lagrange-gate-"])
    not watch? and (Map.get(props, "Slice") == @slice or named?)
  end

  defp properties(text) do
    for block <- String.split(text, ~r/\n\s*\n/, trim: true),
        props =
          Map.new(
            for(
              l <- String.split(block, "\n"),
              [k, v] <- [String.split(l, "=", parts: 2)],
              do: {k, v}
            )
          ),
        id = props["Id"],
        into: %{},
        do: {id, props}
  end

  defp systemctl(path, args) do
    with exe when is_list(exe) <- :os.find_executable(~c"systemctl", String.to_charlist(path)),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd(List.to_string(exe), args,
             stderr_to_stdout: true,
             deadline: 60_000
           ) do
      {:ok, out}
    else
      _ -> {:error, :unavailable}
    end
  end

  @doc """
  The share of `limit` of one repository when the `holders` of `holders/1`
  hold or want slots beside it: the limit over the repositories, at least 1.
  """
  @spec share(pos_integer(), map()) :: pos_integer()
  def share(limit, holders) do
    repos = 1 + Enum.count(holders, fn {_, h} -> h.running > 0 or h.waiting end)
    max(1, div(limit, repos))
  end

  @doc "The wait line of a repository under its share at the limit."
  @spec share_wait(pos_integer(), pos_integer(), map()) :: String.t()
  def share_wait(share, limit, holders) do
    held =
      holders
      |> Enum.filter(fn {_, h} -> h.running > 0 end)
      |> Enum.sort_by(fn {repo, h} -> {-h.running, repo} end)
      |> Enum.map_join(", ", fn {repo, h} -> "#{Path.basename(repo)}: #{h.running}" end)

    "#{@share_wait}#{share} of #{limit}, held by #{held}"
  end

  @doc """
  The wait line of a repository at or over its share while `starved`, other
  repositories under it, wait.
  """
  @spec over_share_wait(pos_integer(), pos_integer(), [{Path.t(), map()}]) :: String.t()
  def over_share_wait(share, limit, starved) do
    names =
      Enum.map_join(starved, ", ", fn {repo, h} -> "#{Path.basename(repo)}: #{h.running}" end)

    "#{@share_wait}#{share} of #{limit} reached, left to #{names} under its share"
  end

  @doc "Sets the limit of turns at once; `nil` clears it."
  @spec set_turns(pos_integer() | nil) :: :ok
  def set_turns(nil) do
    case Ash.get(Setting, "turns") do
      {:ok, setting} -> Ash.destroy!(setting)
      _ -> :ok
    end

    :ok
  end

  def set_turns(n) when is_integer(n) and n > 0 do
    Ash.create!(Setting, %{key: "turns", value: Integer.to_string(n)}, action: :put)
    :ok
  end
end
