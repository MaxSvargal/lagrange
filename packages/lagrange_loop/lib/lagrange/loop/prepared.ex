defmodule Lagrange.Loop.Prepared do
  @moduledoc """
  What a checkout's preparation cost (`coding-loop/FR-451`): each slot take,
  cold worktree and prepush preparation records one `prepared` event with
  `wall_ms`, `cpu_ms` (the user and system time of its mix children),
  `source` (`slot`, `seed` or `cold`) and `hit` (the seed of its lock key was
  there and the offline fetch passed). `report/1` reads the median and 90th
  percentile of the wall time and the hit rate over a window of them, and
  the median wall of each step (`coding-loop/FR-2129`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @kind "prepared"
  @cpu_key {__MODULE__, :cpu_ms}

  @doc "The event kind."
  @spec kind() :: String.t()
  def kind, do: @kind

  @doc """
  Runs `fun` and returns `{its result, %{"wall_ms", "cpu_ms"}}`. Options:
  `:clock` (`fn -> ms end`, default the monotonic clock) and `:cpu` (`fn ->
  cumulative ms end`, default the CPU `run_mix/3` added up in this process).
  """
  @spec measure((-> result), keyword()) :: {result, map()} when result: term()
  def measure(fun, opts \\ []) do
    clock = opts[:clock] || fn -> System.monotonic_time(:millisecond) end
    cpu = opts[:cpu] || (&cpu_ms/0)
    {t0, c0} = {clock.(), cpu.()}
    result = fun.()
    {result, %{"wall_ms" => clock.() - t0, "cpu_ms" => cpu.() - c0}}
  end

  @doc "Records one `prepared` event for the repository `root`."
  @spec record(Path.t(), String.t() | nil, map()) :: :ok
  def record(root, loop_id, data) do
    Ash.create!(Event, %{loop_id: loop_id, repo_root: root, kind: @kind, data: data},
      action: :record
    )

    :ok
  end

  @doc """
  Runs `argv` in `dir` under `env` as `System.cmd/3` does, through `sh` so
  that the shell's `times` reads the user and system CPU of the command and
  its children, and adds it to this process's count `measure/2` reads.
  """
  @spec run_mix([String.t()], Path.t(), [{String.t(), String.t()}]) ::
          {String.t(), non_neg_integer()}
  def run_mix([exe | args], dir, env) do
    file =
      Path.join(
        System.tmp_dir!(),
        "loop-times-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    script = ~s("$@"; s=$?; times > "$0"; exit $s)

    try do
      result =
        Lagrange.Loop.Spawn.cmd("sh", ["-c", script, file, exe | args],
          deadline: 3_600_000,
          cd: dir,
          env: env,
          stderr_to_stdout: true
        )

      add_cpu(times_ms(File.read(file)))
      result
    after
      File.rm(file)
    end
  end

  @doc "The CPU milliseconds `run_mix/3` counted in this process."
  @spec cpu_ms() :: non_neg_integer()
  def cpu_ms, do: Process.get(@cpu_key, 0)

  defp add_cpu(ms), do: Process.put(@cpu_key, cpu_ms() + ms)

  # `times` prints the shell's own times, then its children's: user and system.
  defp times_ms({:ok, text}) do
    case String.split(text, "\n", trim: true) do
      [_self, children | _] ->
        ~r/(\d+)m([\d.]+)s/
        |> Regex.scan(children)
        |> Enum.map(fn [_, m, s] -> String.to_integer(m) * 60_000 + seconds_ms(s) end)
        |> Enum.sum()

      _ ->
        0
    end
  end

  defp times_ms(_), do: 0

  defp seconds_ms(s) do
    {f, _} = Float.parse(s)
    round(f * 1000)
  end

  @doc "The `prepared` events of `root` recorded at or after `since`."
  @spec events(Path.t(), DateTime.t()) :: [map()]
  def events(root, since) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^@kind and inserted_at >= ^since)
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end

  @doc """
  The figures over the event data `events`: `count`, the median and 90th
  percentile of `wall_ms` and the median of `cpu_ms` (nearest rank), the
  `hit_rate` in percent, the count by `source`, the median wall of each
  step over the events that ran it (`steps_median_ms`) and the count of
  preparations that ran no mix command (`remote`, `coding-loop/FR-2129`).
  A seed build (`source` `seed_build`, `coding-loop/FR-1633`) counts in
  `seed_builds` and `seed_build_wall_median_ms` only.
  """
  @spec report([map()]) :: map()
  def report(all) do
    {builds, events} = Enum.split_with(all, &(&1["source"] == "seed_build"))
    walls = Enum.map(events, &(&1["wall_ms"] || 0))
    cpus = Enum.map(events, &(&1["cpu_ms"] || 0))
    hits = Enum.count(events, &(&1["hit"] == true))

    steps =
      events
      |> Enum.flat_map(&Map.to_list(&1["steps_ms"] || %{}))
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {step, ms} -> {step, rank(ms, 0.5)} end)

    %{
      "count" => length(events),
      "steps_median_ms" => steps,
      "remote" => Enum.count(events, &(&1["remote"] == true)),
      "wall_median_ms" => rank(walls, 0.5),
      "wall_p90_ms" => rank(walls, 0.9),
      "cpu_median_ms" => rank(cpus, 0.5),
      "hit_rate" => if(events == [], do: nil, else: round(hits * 100 / length(events))),
      "sources" => Enum.frequencies_by(events, &(&1["source"] || "cold")),
      "seed_builds" => length(builds),
      "seed_build_wall_median_ms" => rank(Enum.map(builds, &(&1["wall_ms"] || 0)), 0.5)
    }
  end

  @doc "The report as the CLI prints it, over `days` days."
  @spec lines(map(), pos_integer()) :: [String.t()]
  def lines(%{"count" => 0}, days), do: ["prepared: no preparation in #{days} days"]

  def lines(report, days) do
    sources =
      report["sources"] |> Enum.sort() |> Enum.map_join(", ", fn {s, n} -> "#{s} #{n}" end)

    steps =
      (report["steps_median_ms"] || %{})
      |> Enum.sort()
      |> Enum.map_join(", ", fn {step, ms} -> "#{step} #{seconds(ms)}" end)

    [
      "prepared: #{report["count"]} in #{days} days (#{sources})",
      "wall: median #{seconds(report["wall_median_ms"])}, 90th percentile #{seconds(report["wall_p90_ms"])}",
      "cpu: median #{seconds(report["cpu_median_ms"])}",
      "seed hit rate: #{report["hit_rate"]} percent"
    ] ++
      if(steps == "", do: [], else: ["steps: median #{steps}"]) ++
      ["without a mix command: #{report["remote"] || 0}"] ++
      if(report["seed_builds"] in [nil, 0],
        do: [],
        else: [
          "seed builds: #{report["seed_builds"]}, wall median " <>
            seconds(report["seed_build_wall_median_ms"])
        ]
      )
  end

  defp seconds(ms), do: "#{Float.round(ms / 1000, 1)} s"

  defp rank([], _p), do: 0

  defp rank(values, p) do
    sorted = Enum.sort(values)
    Enum.at(sorted, max(ceil(p * length(sorted)) - 1, 0))
  end
end
