defmodule Gatehouse.HeavyRun.Seat do
  @moduledoc """
  A machine as a place heavy runs go (`testing/FR-1346`, `testing/FR-1348`):
  its name, CPUs, five-minute and one-minute load (`testing/FR-1409`), load
  ceiling, the duration history its runs leave, and the report `mix
  gatehouse.heavy seat` prints and a remote asker reads. The ceiling is the load per CPU (`heavy: [load_per_cpu:]`,
  else `GATEHOUSE_LOAD_PER_CPU`, else 1.5) times the machine's CPUs, read once by each
  process that admits; `GATEHOUSE_LOADAVG` (or the `:loadavg` override, a
  file or a number) names a file read in place of the machine's load, `GATEHOUSE_SEAT_CPUS` a CPU count.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.Records
  alias Gatehouse.HeavyRun.Queue.Tickets

  @per_cpu 1.5
  @keep 200
  @median_of 5
  @least 3

  @type duration :: %{String.t() => term()}

  @doc "The seat's name: `heavy: [seat:]`, else the whole host name, as the agent sends it."
  @spec name(Path.t()) :: String.t()
  def name(root \\ Gatehouse.Config.root()) do
    case heavy(root)[:seat] do
      name when is_binary(name) and name != "" ->
        name

      _ ->
        {:ok, host} = :net.gethostname()
        to_string(host)
    end
  end

  @doc """
  The CPUs heavy work may use: the machine's CPUs this process may run on,
  on Linux at most the cgroup's `cpu.max`. Not the VM's schedulers: a VM
  started with `+S N:N` (an agent's or a gate's child) would read its own
  share and hold every run under a ceiling of a few cores.
  """
  @spec cpus() :: pos_integer()
  def cpus, do: set_cpus() || min(machine_cpus(), cgroup_cpus() || machine_cpus())

  @doc """
  The CPUs the load average is spread over: the whole machine's, whatever
  `cpu.max` leaves this process. A run under a quota of 13 of 64 cores that
  held the machine's load of 50 against 13 cores would never see a free seat.
  """
  @spec load_cpus() :: pos_integer()
  def load_cpus, do: set_cpus() || machine_cpus()

  defp set_cpus do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_SEAT_CPUS") || "") do
      {cpus, ""} when cpus > 0 -> cpus
      _ -> nil
    end
  end

  defp machine_cpus do
    Enum.find_value(
      [:logical_processors_available, :logical_processors_online, :logical_processors],
      System.schedulers_online(),
      fn key ->
        case :erlang.system_info(key) do
          count when is_integer(count) and count > 0 -> count
          _ -> nil
        end
      end
    )
  end

  defp cgroup_cpus do
    with {:ok, max} <- cpu_max(),
         [quota, period] <- String.split(max),
         {quota, ""} <- Integer.parse(quota),
         {period, ""} when period > 0 <- Integer.parse(period) do
      max(1, ceil(quota / period))
    else
      _ -> nil
    end
  end

  defp cpu_max do
    with nil <- Gatehouse.Config.override(:cpu_max),
         {:unix, :linux} <- :os.type(),
         {:ok, groups} <- File.read("/proc/self/cgroup"),
         [_, path] <- Regex.run(~r/^0::(\S*)$/m, groups) do
      File.read(Path.join(["/sys/fs/cgroup", path, "cpu.max"]))
    else
      text when is_binary(text) -> {:ok, text}
      _ -> :error
    end
  end

  @doc """
  The five-minute load average, the figure every comparison with the ceiling
  reads (`testing/FR-1409`), or nil where it cannot be read.
  """
  @spec load() :: float() | nil
  def load, do: loads().five

  @doc "The one-minute load average, or nil where it cannot be read."
  @spec one_minute() :: float() | nil
  def one_minute, do: loads().one

  @doc """
  Both figures: the first and second of `/proc/loadavg`, of `sysctl -n
  vm.loadavg` or of the `GATEHOUSE_LOADAVG` file; a number sets both, and a
  text with one figure gives it as both.
  """
  @spec loads() :: %{one: float() | nil, five: float() | nil}
  def loads do
    text =
      case {Gatehouse.Config.override(:loadavg) || Gatehouse.Config.env("GATEHOUSE_LOADAVG"),
            :os.type()} do
        {load, _} when is_number(load) -> {:ok, to_string(load)}
        {path, _} when is_binary(path) and path != "" -> File.read(path)
        {_, {:unix, :linux}} -> File.read("/proc/loadavg")
        {_, {:unix, :darwin}} -> sysctl()
        _ -> :error
      end

    figures =
      case text do
        {:ok, text} -> for word <- String.split(text), {load, ""} <- [Float.parse(word)], do: load
        _ -> []
      end

    case figures do
      [one, five | _] -> %{one: one, five: five}
      [one] -> %{one: one, five: one}
      [] -> %{one: nil, five: nil}
    end
  end

  defp sysctl do
    case System.cmd("sysctl", ~w(-n vm.loadavg), stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      _ -> :error
    end
  rescue
    _ -> :error
  end

  @doc "The load per CPU: `heavy: [load_per_cpu:]`, else `GATEHOUSE_LOAD_PER_CPU`, else #{@per_cpu}."
  @spec per_cpu(Path.t()) :: float()
  def per_cpu(root \\ Gatehouse.Config.root()) do
    with nil <- positive(heavy(root)[:load_per_cpu]),
         nil <- positive(Gatehouse.Config.env("GATEHOUSE_LOAD_PER_CPU")) do
      @per_cpu
    end
  end

  defp positive(value) when is_number(value) and value > 0, do: value * 1.0

  defp positive(value) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} when number > 0 -> number
      _ -> nil
    end
  end

  defp positive(_value), do: nil

  @doc "The load ceiling: the load per CPU times the CPUs the load is spread over (`load_cpus/0`)."
  @spec ceiling(Path.t()) :: float()
  def ceiling(root \\ Gatehouse.Config.root()), do: per_cpu(root) * load_cpus()

  @doc """
  Why the five-minute figure of `loads` keeps heavy work back under
  `ceiling`, the one-minute figure beside it when it differs, else nil.
  """
  @spec over(%{one: float() | nil, five: float() | nil}, number()) :: String.t() | nil
  def over(%{five: five, one: one}, ceiling) when is_number(five) and five >= ceiling do
    beside = if is_number(one) and one != five, do: " (one minute #{number(one)})", else: ""
    "load #{number(five)} over ceiling #{number(ceiling)}#{beside}"
  end

  def over(_loads, _ceiling), do: nil

  @doc "A load or a ceiling as a line prints it: whole numbers without a fraction."
  @spec number(number()) :: String.t()
  def number(value) when value == trunc(value), do: Integer.to_string(trunc(value))
  def number(value), do: Float.to_string(Float.round(value * 1.0, 2))

  @doc """
  A command's gate kind: `prepush` for `mix prepush`, `mix precommit` for `mix
  precommit` and `mix gatehouse.step precommit` alike (`coding-loop/FR-772`),
  `step:NAME` for `mix gatehouse.step NAME`, else its first two words; a
  leading `mise exec --` is not part of it.
  """
  @spec kind([String.t()]) :: String.t()
  def kind(command) do
    words = Enum.map(command, &Path.basename/1)

    words =
      case words do
        ["mise", "exec" | rest] -> rest |> Enum.drop_while(&(&1 != "--")) |> Enum.drop(1)
        words -> words
      end

    case words do
      ["mix", p | _] when p in ["check", "prepush"] -> "prepush"
      ["mix", "gatehouse.step", name | _] -> same_kind("step:" <> name)
      words -> words |> Enum.take(2) |> Enum.join(" ")
    end
  end

  # A precommit run as its step alone is the precommit's kind, for rows written
  # before the kinds were one (`coding-loop/FR-772`).
  defp same_kind("step:precommit"), do: "mix precommit"
  defp same_kind(kind), do: kind

  @doc "The duration history beside the queue."
  @spec history_path() :: Path.t()
  def history_path, do: Path.join(Records.state_dir(), "gatehouse/seat-history.tsv")

  @doc """
  Appends one run's row, `kind`, its seconds, its exit, the highest load it
  saw and the `project` it ran for, keeping the last #{@keep} rows of each
  kind and project. The caller holds the queue lock.
  """
  @spec record(String.t(), number(), integer(), number() | nil, String.t() | nil) :: :ok
  def record(kind, seconds, exit, load_max, project \\ nil) do
    kind = same_kind(kind)

    row = %{
      "kind" => kind,
      "seconds" => round(seconds),
      "exit" => exit,
      "load_max" => load_max,
      "at" => System.os_time(:second),
      "project" => project
    }

    rows = history() ++ [row]
    over = Enum.count(rows, &(&1["kind"] == kind and &1["project"] == project)) - @keep
    rows = drop_oldest(rows, {kind, project}, over)

    Gatehouse.AtomicFile.write!(history_path(), Enum.map(rows, &line/1))
  end

  defp drop_oldest(rows, _key, over) when over <= 0, do: rows

  defp drop_oldest([%{"kind" => kind, "project" => project} | rows], {kind, project}, over),
    do: drop_oldest(rows, {kind, project}, over - 1)

  defp drop_oldest([row | rows], key, over), do: [row | drop_oldest(rows, key, over)]

  defp line(row) do
    load = if is_number(row["load_max"]), do: number(row["load_max"]), else: ""
    fields = [row["kind"], row["seconds"], row["exit"], load, row["at"], row["project"] || ""]
    Enum.join(fields, "\t") <> "\n"
  end

  @doc """
  The project a checkout at `root` belongs to, the same in every clone and
  worktree of it: the module its `mix.exs` defines, else the directory name.
  """
  @spec project(Path.t()) :: String.t()
  def project(root) do
    with {:ok, text} <- File.read(Path.join(root, "mix.exs")),
         [_, module] <- Regex.run(~r/defmodule\s+([\w.]+)\s+do/, text) do
      module
    else
      _ -> Path.basename(Path.expand(root))
    end
  end

  @doc "The history rows, oldest first."
  @spec history() :: [map()]
  def history do
    case File.read(history_path()) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [kind, seconds, exit, load, at | project] <- [String.split(line, "\t")],
            {seconds, ""} <- [Integer.parse(seconds)],
            {exit, ""} <- [Integer.parse(exit)] do
          %{
            "kind" => same_kind(kind),
            "seconds" => seconds,
            "exit" => exit,
            "load_max" => parse_load(load),
            "at" => at,
            "project" => Enum.find(project, &(&1 != ""))
          }
        end

      {:error, _} ->
        []
    end
  end

  defp parse_load(text) do
    case Float.parse(text) do
      {load, ""} -> load
      _ -> nil
    end
  end

  @doc """
  The seat's duration for `kind`: the median of its last #{@median_of} green
  rows, a run stopped at its wall time counted at its wall (`testing/FR-1515`), once #{@least} exist, `source` `history`; else the median of the last
  #{@median_of} passed `gate_run` events of that gate (`precommit` for `mix
  precommit`, `gate_step` of that step
  for `step:NAME`) under `root`, `source` `gate_run`; else the rows there are;
  else nil. `fallback`: those events prepared by one read (`testing/FR-1837`),
  else the store is read for this kind alone.
  """
  @spec duration(String.t(), Path.t(), [map()], map() | nil) :: duration() | nil
  def duration(kind, root, rows \\ history(), fallback \\ nil) do
    last = last_samples(kind, rows)

    cond do
      length(last) >= @least -> measured(last, "history")
      (events = events(kind, root, fallback)) != [] -> measured(events, "gate_run")
      last != [] -> measured(last, "history")
      true -> nil
    end
  end

  defp last_samples(kind, rows) do
    samples = for %{"kind" => ^kind} = row <- rows, s = sample(row), do: s
    Enum.take(samples, -@median_of)
  end

  # `testing/FR-1515`: a run stopped at its wall time (exit 124) took at least that long.
  defp sample(%{"exit" => 0, "seconds" => seconds}), do: seconds
  defp sample(%{"exit" => 124, "seconds" => seconds} = row), do: max(seconds, row["wall"] || 0)
  defp sample(_row), do: nil

  defp measured(samples, source),
    do: %{"seconds" => median(samples), "samples" => length(samples), "source" => source}

  @doc "The median of `numbers`, the mean of the middle two for an even count, rounded."
  @spec median([number()]) :: integer()
  def median(numbers) do
    sorted = Enum.sort(numbers)
    middle = div(length(sorted), 2)

    if rem(length(sorted), 2) == 1,
      do: round(Enum.at(sorted, middle)),
      else: round((Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2)
  end

  defp events("step:" <> step, _root, %{} = fallback), do: Map.get(fallback, {:step, step}, [])
  defp events(kind, _root, %{} = fallback), do: Map.get(fallback, {:gate, gate(kind)}, [])

  defp events("step:" <> step, root, nil) do
    seconds =
      for %{"data" => %{"step" => ^step, "status" => "ok", "seconds" => s}} <-
            read_events(root, "gate_step"),
          do: s

    Enum.take(seconds, -@median_of)
  end

  defp events(kind, root, nil) do
    gate = gate(kind)

    seconds =
      for %{"data" => %{"gate" => ^gate, "status" => "passed", "seconds" => s}} <-
            read_events(root, "gate_run"),
          do: s

    Enum.take(seconds, -@median_of)
  end

  # A precommit's `gate_run` events name the gate `precommit`, its kind is `mix precommit`.
  defp gate("mix precommit"), do: "precommit"
  defp gate(kind), do: kind

  # `testing/FR-1837`: one read for every kind of a report, only when one is short of rows.
  defp fallback(kinds, rows, root, read) do
    if Enum.all?(kinds, &(length(last_samples(&1, rows)) >= @least)),
      do: %{},
      else: prepare(root, read)
  end

  defp prepare(root, read) do
    events =
      try do
        read.(root, [])
      rescue
        _ -> []
      end

    events
    |> Enum.reduce(%{}, fn
      %{"kind" => "gate_step", "data" => %{"step" => step, "status" => "ok", "seconds" => s}},
      acc ->
        Map.update(acc, {:step, step}, [s], &[s | &1])

      %{"kind" => "gate_run", "data" => %{"gate" => gate, "status" => "passed", "seconds" => s}},
      acc ->
        Map.update(acc, {:gate, gate}, [s], &[s | &1])

      _event, acc ->
        acc
    end)
    |> Map.new(fn {key, seconds} ->
      {key, seconds |> Enum.reverse() |> Enum.take(-@median_of)}
    end)
  end

  defp read_events(root, kind) do
    Gatehouse.Events.read(root, kind: kind)
  rescue
    _ -> []
  end

  @doc """
  The seat's report: its name, CPUs, load, ceiling, heavy seats, each held run
  with its kind and elapsed seconds, each queued run in admission order, and
  the duration of every kind it recorded or holds, measured over the rows of
  `root`'s project alone (a row from before the column counts for none). It
  reads the queue without its lock and changes nothing. `ceiling:` a ceiling read earlier;
  `read_events:` the events reader, `Gatehouse.Events.read/2` by default.
  """
  @spec report(Path.t(), keyword()) :: map()
  def report(root \\ Gatehouse.Config.root(), opts \\ []) do
    queue = Gatehouse.HeavyRun.Queue.dir()
    tickets = Tickets.all(queue)
    now = System.os_time(:microsecond)
    project = project(root)
    rows = Enum.filter(history(), &(&1["kind"] == "transport" or &1["project"] == project))
    loads = loads()

    held =
      for %{"state" => state} = ticket <- tickets, state in ["running", "claimed"] do
        %{
          "id" => ticket["id"],
          "kind" => ticket_kind(ticket),
          "state" => state,
          "elapsed" => div(now - (ticket["admitted"] || ticket["enqueued"]), 1_000_000)
        }
      end

    queued =
      for %{"state" => "queued"} = ticket <- tickets do
        %{
          "id" => ticket["id"],
          "kind" => ticket_kind(ticket),
          "branch" => ticket["branch"],
          "sha" => ticket["sha"],
          "repo" => repo_name(ticket),
          "waiting" => ticket["waiting"]
        }
      end

    kinds =
      Enum.uniq(Enum.map(rows, & &1["kind"]) ++ Enum.map(held ++ queued, & &1["kind"]))
      |> Enum.reject(&(&1 == "transport"))

    read = Keyword.get(opts, :read_events, &Gatehouse.Events.read/2)
    fallback = fallback(["transport" | kinds], rows, root, read)

    durations =
      for kind <- kinds,
          duration = duration(kind, root, rows, fallback),
          into: %{},
          do: {kind, duration}

    transport = duration("transport", root, rows, fallback)

    %{
      "seat" => name(root),
      "cpus" => cpus(),
      "load" => loads.five,
      "load_one_minute" => loads.one,
      "ceiling" => Keyword.get_lazy(opts, :ceiling, fn -> ceiling(root) end),
      "heavy_seats" => HeavyRun.count(),
      "held" => held,
      "queued" => queued,
      "durations" => durations,
      "transport" => transport && transport["seconds"]
    }
  end

  @doc "A ticket's kind, read from its command when it predates the field."
  @spec ticket_kind(map()) :: String.t()
  def ticket_kind(%{"kind" => kind}) when is_binary(kind), do: same_kind(kind)
  def ticket_kind(ticket), do: kind(ticket["command"] || [])

  defp repo_name(%{"root" => root}) when is_binary(root), do: Path.basename(root)
  defp repo_name(_ticket), do: nil

  @doc "The report as `mix gatehouse.heavy seat` prints it."
  @spec text(map()) :: String.t()
  def text(report) do
    held = for run <- report["held"], do: "  #{run["id"]}  #{run["kind"]}  #{run["elapsed"]} s"

    queued =
      for {run, index} <- Enum.with_index(report["queued"], 1),
          do: "  #{index}. #{run["id"]}  #{run["kind"]}"

    durations =
      for {kind, d} <- Enum.sort(report["durations"]),
          do: "  #{kind}  #{d["seconds"]} s over #{d["samples"]} (#{d["source"]})"

    load = if report["load"], do: number(report["load"]), else: "unknown"

    Enum.join(
      [
        "seat #{report["seat"]}: #{report["cpus"]} CPUs, load #{load}, ceiling #{number(report["ceiling"])}, #{report["heavy_seats"]} heavy seats",
        "held:" | lines(held)
      ] ++ ["queued:" | lines(queued)] ++ ["durations:" | lines(durations)],
      "\n"
    )
  end

  defp lines([]), do: ["  none"]
  defp lines(lines), do: lines

  defp heavy(root) do
    case Gatehouse.Config.section(:heavy, root) do
      section when is_list(section) -> section
      _ -> []
    end
  rescue
    _ -> []
  end
end
