defmodule Gatehouse.Tests.Lanes do
  @moduledoc """
  Test lanes side by side: each lane its own `mix test` in its own
  directory, a log per lane, a limited number at once, a red lane's failed
  tests rerun alone and named a bug or load. The lanes come from the `tests: [lanes:]` module, a
  `Gatehouse.Tests.Lanes.Table`.

  A lane is `{name, dir, args, env}`, `args` a `mix test` argument list or
  `{:script, path}`.
  """
  @moduledoc tier: :public

  alias Gatehouse.Base
  alias Gatehouse.FailFast
  alias Gatehouse.Glob
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.BuildRegistry
  alias Gatehouse.Tests.DepBuilds
  alias Gatehouse.Tests.DirCompiles
  alias Gatehouse.Tests.FlakeLedger
  alias Gatehouse.Tests.ItemMerge
  alias Gatehouse.Tests.LaneTotals
  alias Gatehouse.Tests.Nightly
  alias Gatehouse.Tests.OnlyTags
  alias Gatehouse.Tests.Parts
  alias Gatehouse.Tests.Prediction
  alias Gatehouse.Tests.Risk
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.StartOverhead
  alias Gatehouse.Tests.Store
  alias Gatehouse.Tests.SuiteChecks
  alias Gatehouse.Tests.UnrelatedReds
  alias Gatehouse.Tests.Watch

  @type lane ::
          {String.t(), Path.t(), [String.t()] | {:script, Path.t()}, [{String.t(), String.t()}]}

  defmodule Table do
    @moduledoc "The lane table of a project: its base lanes and how each splits."
    @moduledoc tier: :extension

    @doc "One lane or more per suite, before partitioning."
    @callback base_lanes() :: [Gatehouse.Tests.Lanes.lane()]

    @doc """
    How the base lane `name` splits: `:partitioned` into the run's partitions,
    `:serial` the lane that takes only machine-global files and splits half
    again as far, `:single` not at all.
    """
    @callback split(name :: String.t()) :: :partitioned | :serial | :single

    @doc """
    The touch set of the slow base lane `name`, `nil` for a lane every run starts
    (`testing/FR-2082`): in a run with a base the lane starts only when the diff changes
    a file one of the globs matches or one of its tests reaches. `GATEHOUSE_DEFERRED=run`
    and a run with no base start it.
    """
    @callback deferred(name :: String.t()) :: [touch: [String.t()]] | nil

    @doc "The lanes the run prepares under `dir` before any starts."
    @callback prepare(lanes :: [Gatehouse.Tests.Lanes.lane()], dir :: Path.t()) ::
                [Gatehouse.Tests.Lanes.lane()]

    @doc "The args a lane in `dir` adds so it runs on the shared build."
    @callback compiled(dir :: Path.t()) :: [String.t()]

    @doc "The env a suite in `dir` runs with outside a lane, as the quarantine lane does."
    @callback suite_env(dir :: Path.t()) :: [{String.t(), String.t()}]

    @doc "The selected tests a tier lane runs instead, `%{test => true}`."
    @callback held(root :: Path.t(), tests :: [Path.t()]) :: map()

    @doc "The failed tests the project's ledger already knows, each `file: test name` as a lane log prints it."
    @callback known_failures(root :: Path.t()) :: [String.t()]

    @doc "The tags every affected lane excludes, each run by a tier lane of its own."
    @callback held_tags() :: [String.t()]

    @doc "The lanes `--gate` adds to an affected run with `args`."
    @callback gate_lanes(args :: [String.t()]) :: [Gatehouse.Tests.Lanes.lane()]

    @doc "The lanes the named set `name` runs, given `args`."
    @callback named_lanes(name :: String.t(), args :: [String.t()]) ::
                [Gatehouse.Tests.Lanes.lane()]

    @doc "How many lanes run at once, pinned; `nil` leaves it to `Gatehouse.Budget`."
    @callback at_once() :: pos_integer() | nil

    @doc "How many partitions a partitioned lane splits into, pinned; `nil` for one a running lane."
    @callback partitions() :: pos_integer() | nil

    @doc "How many machine-global items a rank of the serial lane is cut into, and run at once; two without it."
    @callback machine_global_partitions() :: pos_integer()

    @doc "How many test cases each lane runs at once, pinned; `nil` leaves it to `Gatehouse.Budget`."
    @callback cases() :: pos_integer() | nil

    @doc "The test database's `max_connections`, which bounds the cases of every lane together."
    @callback db_connections() :: pos_integer() | nil

    @doc "The env variables naming an endpoint port, each a free one in every lane and retry."
    @callback ports() :: [String.t()]

    @doc """
    The args a lane in `dir` adds to run only the suites the test kit mounts there, with the
    mount on; `nil` when `dir` mounts none. A lane that names test files runs with the mount off
    (`recorded/2`), so `mounted/2` gives each such `dir` this lane of its own.
    """
    @callback mounted(dir :: Path.t()) :: [String.t()] | nil

    @optional_callbacks prepare: 2,
                        deferred: 1,
                        mounted: 1,
                        compiled: 1,
                        suite_env: 1,
                        held: 2,
                        held_tags: 0,
                        known_failures: 1,
                        gate_lanes: 1,
                        named_lanes: 2,
                        at_once: 0,
                        partitions: 0,
                        machine_global_partitions: 0,
                        cases: 0,
                        db_connections: 0,
                        ports: 0
  end

  defmodule OneSuite do
    @moduledoc "The lane table of a project whose `.gatehouse.exs` names none: its one suite."
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"test", "", [], []}]

    @impl true
    def split(_name), do: :single
  end

  @machine_global 2

  @doc """
  The lane table module of the project at `root`, `OneSuite` when it names none. A lane
  whose `c:Table.deferred/1` names no touch set raises.
  """
  def table(root \\ Gatehouse.Config.root()) do
    table = Code.ensure_loaded!(Settings.get(root).lanes || OneSuite)
    deferrable(table)
    table
  end

  # testing/FR-2082: the base lanes that declare `deferred:`, each with its globs.
  defp deferrable(table) do
    if function_exported?(table, :deferred, 1) do
      for {name, _dir, _args, _env} = lane <- table.base_lanes(),
          declared = table.deferred(name),
          do: {lane, touch!(name, declared)}
    else
      []
    end
  end

  defp touch!(name, declared) do
    with [touch: [_ | _] = globs] <- declared, true <- Enum.all?(globs, &is_binary/1) do
      globs
    else
      _malformed ->
        Mix.raise(
          "lane #{name}: `deferred:` must be `[touch: [glob]]` with one glob or more, got: #{inspect(declared)}"
        )
    end
  end

  @doc false
  # The base lanes this run starts, `selection` without what only a deferred lane runs, and the
  # deferred lanes' names (`testing/FR-2082`). A deferred lane's file that another lane runs too
  # leaves no pass, since a part of it did not run.
  def deferring(table, root, selection) do
    lanes = table.base_lanes()
    {graph, deferred} = untouched(table, root)
    started = lanes -- deferred
    names = Enum.map(deferred, &elem(&1, 0))

    for name <- names,
        do:
          Mix.shell().info(
            "lane #{name} deferred: no file of its touch set changed, the nightly runs it"
          )

    {started, without(selection, graph, deferred, started), names}
  end

  defp untouched(table, root) do
    with [_ | _] = slow <- deferrable(table),
         false <- Gatehouse.Config.env("GATEHOUSE_DEFERRED") == "run",
         base = Base.ref(root),
         nil <- Base.skip(root, base),
         {:ok, fork} <- Base.fork(root, base),
         {:ok, [_ | _] = changes} <- Base.changes_since(root, fork),
         paths = Enum.map(changes, &elem(&1, 1)),
         [_ | _] = untouched <-
           for({lane, touch} <- slow, not Enum.any?(paths, &Glob.match?(touch, &1)), do: lane) do
      graph = Affected.graph(root, Store.default(root))
      reached = for {test, _cause} <- Affected.since(graph, fork), do: test
      {graph, Enum.filter(untouched, &(own_tests(graph, &1, reached) == []))}
    else
      _every_lane -> {nil, []}
    end
  end

  defp own_tests(graph, {_name, app_dir, args, _env}, tests) do
    tags = OnlyTags.tags(args)

    Enum.filter(tests, fn test ->
      Affected.in_dir?(test, app_dir) and (tags == [] or OnlyTags.holds?(graph, test, tags))
    end)
  end

  defp without(selection, _graph, deferred, _started) when selection == nil or deferred == [],
    do: selection

  defp without(selection, graph, deferred, started) do
    {shared, own} =
      deferred
      |> Enum.flat_map(&own_tests(graph, &1, selection.tests))
      |> Enum.split_with(fn test ->
        Enum.any?(started, fn {_name, dir, _args, _env} -> Affected.in_dir?(test, dir) end)
      end)

    run = run_file(selection.run)
    keys = Map.drop(run.keys, Enum.map(shared, &Path.join(run.root, &1)))
    File.write!(selection.run, :erlang.term_to_binary(%{run | keys: keys}))
    %{selection | tests: selection.tests -- own}
  end

  defp run_file(path), do: path |> File.read!() |> :erlang.binary_to_term()

  # Names the deferred lanes in the step's stats, which its summary row prints.
  defp noting([], fun), do: fun.()

  defp noting(names, fun) do
    fun.()
  after
    stats = Process.get(:gatehouse_step_stats) || %{}
    names = Enum.map(names, &Gatehouse.Events.key/1)
    Process.put(:gatehouse_step_stats, Map.put(stats, "deferred_lanes", names))
  end

  @doc """
  `mix gatehouse.lanes`: every base lane, partitioned. `--full` records passes
  and fails on a closure miss; `--set NAME` runs the table's named lanes;
  `--dry-run` prints the lanes and their env and runs nothing. Other args
  replace every lane's args. Every suite, with or without `--full`, is a heavy
  run (`testing/FR-935`).
  """
  def main(args, opts \\ []) do
    if Enum.any?(args, &(&1 in ["--help", "-h"])), do: usage(), else: lanes_main(args, opts)
  end

  defp usage do
    Mix.shell().info("""
    mix test.lanes [--full | --set NAME] [--dry-run] [mix test arguments]
      --full      record passes; a closure miss fails the run
      --set NAME  run the table's named lanes
      --dry-run   print the lanes and their env, run nothing
      -h, --help  print this and exit
    Other arguments replace every lane's `mix test` arguments.
    """)
  end

  defp lanes_main(args, opts) do
    root = Keyword.get(opts, :root, Gatehouse.Config.root())
    table = Keyword.get_lazy(opts, :table, fn -> table(root) end)
    {dry_run?, args} = {"--dry-run" in args, args -- ["--dry-run"]}

    if not dry_run? and args in [[], ["--full"]],
      do: Gatehouse.PrepushGrant.refuse!(Enum.join(["mix gatehouse.lanes" | args], " "))

    {lanes, selection, deferred} =
      case args do
        ["--set", name | rest] ->
          {call(table, :named_lanes, [name, rest], []), nil, []}

        _ ->
          selection = if "--full" in args, do: Affected.full(root)

          {base, selection, deferred} =
            if args in [[], ["--full"]],
              do: deferring(table, root, selection),
              else: {table.base_lanes(), selection, []}

          lanes = side_by_side_lanes(table, args -- ["--full"], root, base)
          {if(selection, do: recorded(lanes, selection), else: lanes), selection, deferred}
      end

    noting(deferred, fn ->
      ending_held(dry_run?, fn ->
        lanes_run(lanes, selection, args, dry_run?, root, table, opts)
      end)
    end)
  end

  defp lanes_run(lanes, selection, args, dry_run?, root, table, opts) do
    cond do
      dry_run? ->
        print(lanes)

      lanes == [] ->
        Mix.shell().info("lanes: none to run")

      args in [[], ["--full"]] ->
        label = Enum.join(["mix test.lanes" | args], " ")
        full = Keyword.merge([root: root, table: table, full: true], opts)

        Gatehouse.Gates.stoppable(label, fn ->
          Gatehouse.HeavyRun.hold(label, fn -> run(lanes, selection, full) end, root: root)
        end)

      true ->
        run(lanes, selection, Keyword.merge([root: root, table: table], opts))
    end
  end

  @doc """
  `mix gatehouse.affected`: the selected tests in the table's lanes; `--gate`
  adds the table's gate lanes to the same pool; with `--dry-run` it prints
  them and runs none; `--files F1,F2` selects exactly those files and no
  gate lanes (`testing/FR-1422`). The lanes start likely failures first
  (`Gatehouse.Tests.Risk.order/2`). `--gate-name NAME` names the gate whose
  test step this is, the `gate:` option of `run/3` (`testing/FR-1291`).
  """
  def affected(args, opts \\ []) do
    {gate_name, args} = gate_name(args)
    root = Keyword.get(opts, :root, Gatehouse.Config.root())
    table = Keyword.get_lazy(opts, :table, fn -> table(root) end)

    gate =
      if "--gate" in args and "--files" not in args,
        do: call(table, :gate_lanes, [args -- ["--gate"]], []),
        else: []

    dry_run? = "--dry-run" in args
    opts = Keyword.merge([root: root, table: table, gate: gate_name], opts)

    ending_held(dry_run?, fn -> affected_run(root, table, args, gate, dry_run?, opts) end)
  end

  defp affected_run(root, table, args, gate, dry_run?, opts) do
    case {Affected.select(root, args -- ["--gate"]), gate} do
      {:none, []} ->
        :ok

      {:none, gate} when dry_run? ->
        print(Risk.order([], gate))

      {:none, gate} ->
        Mix.Task.run("compile")
        run(Risk.order([], gate), nil, opts)

      {{:run, selection}, gate} ->
        Mix.Task.run("compile")

        {base, selection, deferred} =
          if "--files" in args,
            do: {table.base_lanes(), selection, []},
            else: deferring(table, root, selection)

        noting(deferred, fn ->
          lanes = affected_lanes(table, root, selection, lanes: base)

          case if("--files" not in args, do: Parts.cut(selection, root)) do
            nil ->
              run_selected(lanes, table, selection, gate, opts)

            cut ->
              Parts.run(cut, root, &run_part(&1, &2, table, root, selection, base, gate, opts))
          end
        end)
    end
  end

  defp run_selected(lanes, table, selection, gate, opts) do
    case plan(recorded(lanes, selection), gate, table) do
      [] -> Mix.shell().info("lanes: none to run")
      lanes -> run(lanes, selection, opts)
    end
  end

  defp run_part(files, turn, table, root, selection, base, gate, opts) do
    selection = %{selection | tests: files}
    gate = if turn == :first, do: gate, else: []
    lanes = affected_lanes(table, root, selection, lanes: base)
    run_selected(lanes, table, selection, gate, opts)
  end

  @doc false
  # The lanes an affected run starts: its recorded `plain` lanes, the gate's and a mount-on lane
  # for each directory whose plain lanes run with the mount off, likely failures first.
  def plan(plain, gate, table), do: Risk.order(plain, gate ++ mounted(plain, table))
  # testing/FR-1076: a failed Docker VM check the table held ends the step on its line once
  # the other lanes ran; a red lane's own failure stays the step's message.
  defp ending_held(dry_run?, fun) do
    result =
      try do
        fun.()
      rescue
        error ->
          Gatehouse.DockerHealth.release()
          reraise error, __STACKTRACE__
      end

    if dry_run?, do: Gatehouse.DockerHealth.release(), else: Gatehouse.DockerHealth.raise_held!()
    result
  end

  defp gate_name(args) do
    case Enum.split_while(args, &(&1 != "--gate-name")) do
      {before, ["--gate-name", name | rest]} -> {name, before ++ rest}
      _ -> {nil, args}
    end
  end

  @doc "Prints each lane with its directory, args and env."
  def print(lanes) do
    for {name, dir, args, env} <- lanes do
      command =
        case args do
          {:script, script} -> script
          args -> Enum.join(["mix", "test" | args], " ")
        end

      env = Enum.map_join(env, " ", fn {key, value} -> "#{key}=#{value}" end)
      Mix.shell().info("#{name}: #{command} in #{dir} #{env}")
    end

    :ok
  end

  @doc """
  `lanes` each with the run file of `selection` in its env, so its passes are recorded. A lane
  that names test files also gets `LAGRANGE_TEST_KIT_MOUNT=0`: the kit mounts no derived suite
  there, since their tests are no file of the selection and would pass with no record.
  """
  def recorded(lanes, selection) do
    for {name, dir, args, env} <- lanes do
      env = [{"GATEHOUSE_TEST_PASSES", selection.run} | env]
      env = if names_files?(args), do: [{"LAGRANGE_TEST_KIT_MOUNT", "0"} | env], else: env
      {name, dir, args, env}
    end
  end

  defp names_files?(args) when is_list(args), do: Enum.any?(args, &String.ends_with?(&1, ".exs"))
  defp names_files?(_args), do: false

  @mount_off {"LAGRANGE_TEST_KIT_MOUNT", "0"}

  @doc """
  One lane for each directory whose `lanes` run with the kit's mount off (`recorded/2`) and
  whose `table` names a mount there (`c:Table.mounted/1`): the first such lane's args less its
  test files, plus the table's, with the mount on. Its env carries no run file: the lane
  excludes every other test of each file, which the recorder would count as skipped.
  """
  def mounted(lanes, table) do
    lanes
    |> Enum.filter(fn {_name, _dir, args, env} -> is_list(args) and @mount_off in env end)
    |> Enum.uniq_by(&elem(&1, 1))
    |> Enum.flat_map(fn {_name, dir, args, env} ->
      case call(table, :mounted, [dir], nil) do
        nil ->
          []

        extra ->
          env =
            Enum.reject(
              env,
              &(elem(&1, 0) in ["LAGRANGE_TEST_KIT_MOUNT", "GATEHOUSE_TEST_PASSES"])
            )

          [{mounted_name(dir), dir, unnamed(args) ++ extra, env}]
      end
    end)
  end

  # A lane's args less its test files and its file partitions: the mounted suites live in no file.
  defp unnamed(["--partitions", _count | rest]), do: unnamed(rest)

  defp unnamed([arg | rest]),
    do: if(arg =~ ~r/\.exs(:\d+)*$/, do: [], else: [arg]) ++ unnamed(rest)

  defp unnamed([]), do: []

  defp mounted_name(""), do: "mounted"
  defp mounted_name(dir), do: "#{Path.basename(dir)}-mounted"

  defp call(table, function, args, default) do
    if function_exported?(table, function, length(args)),
      do: apply(table, function, args),
      else: default
  end

  # ⚠️ Resolved: a sandbox profile built from a lane's TMPDIR must match the path the
  # kernel checks, and `/tmp` is a link to `/private/tmp` on macOS.
  defp tmp_root do
    case File.read_link("/tmp") do
      {:ok, target} -> Path.expand(target, "/")
      {:error, _reason} -> "/tmp"
    end
  end

  @doc """
  Runs `lanes` side by side, each its own `mix test`, a log per lane; a green
  lane prints its result line, a red one its log from the first failure. A
  `selection` reports its closure misses. Options: `root:`, `table:`,
  `compile: false` to skip compiling the shared build first, `compile_lanes:
  false` to let each lane compile its own directory instead of one compile
  per directory before the lanes and `--no-deps-check` lanes (`testing/FR-1229`), `compile_lanes: :built` to skip that compile because the directories were compiled on this tree already (`testing/FR-1329`), `rss_cap:` the
  bytes a lane's process tree may hold, else `Gatehouse.Tests.Watch.cap/0`,
  `alone_reruns:` how many times a failed test reruns alone, else `GATEHOUSE_ALONE_RERUNS` or 3.
  `reruns_until:` the Unix time after which no alone rerun starts and the lane stays failed, else
  `GATEHOUSE_RERUNS_UNTIL` or none (`deployment/FR-1679`).
  `alone_wall:` the seconds the alone reruns may take from their start, else `GATEHOUSE_ALONE_WALL_S`
  or 900, and `progress_dir:` where each lane names its pending alone reruns, else
  `GATEHOUSE_PROGRESS_DIR` or nowhere (`testing/FR-1572`).
  `slots:` a slot pool of `slot_pool/1` to take every lane's slot from in place of the
  node's registered one, so a caller with a pool of its own shares none (`testing/FR-1333`).
  `gate:` the gate whose test step this is: in `"prepush"` each lane prints its
  totals as it ends and the step ten serial rows (`testing/FR-1291`).
  `full: true`, a full run's: each lane prints its totals as it ends whatever
  the gate, a partition its own, and a partitioned lane one line once its
  last partition ends or is stopped (`testing/FR-1421`).
  `:ok`, or `{:warned, detail}` when a red lane's failed tests each passed
  every rerun alone (`testing/FR-1006`); a failure raises.
  """
  def run(lanes, selection, opts \\ []) do
    if Keyword.get(opts, :metered, true) do
      meter = meter(Enum.any?(lanes, &containers?/1), opts[:slots])

      try do
        lanes |> run_lanes(selection, opts) |> with_load(meter, opts)
      rescue
        error ->
          with_load(:ok, meter, opts)
          reraise error, __STACKTRACE__
      end
    else
      run_lanes(lanes, selection, opts)
    end
  end

  # testing/FR-1242: the step's CPU over its wall time and its seconds of idle cores beside
  # a queue, for its `gate_step` event; a ratio under `tests: [targets: [cpu_wall:]]` with
  # such seconds warns. A pool this step starts counts from zero.
  # testing/FR-1246: a step with tier items adds the CPU the container engine spent beside
  # it, and the pool's most items at once count from the step's start.
  # ⚠️ It starts no pool: that reads the budget, which asks `docker info`, and a tier whose
  # preflight fails calls no `docker` (`testing/FR-1074/S1`).
  defp meter(containers?, given) do
    slots = given || Process.whereis(:gatehouse_lane_slots)
    status = if slots, do: pool_status(slots), else: %{}
    if slots, do: send(slots, :reset_peak)

    %{
      wall: System.monotonic_time(:millisecond),
      cgroup: Gatehouse.Budget.cpu_usage(),
      containers: containers? && Gatehouse.Budget.container_cpu(),
      idle_queued: status[:idle_queued] || 0,
      lane_ms: status[:lane_ms] || 0
    }
  end

  defp with_load(result, meter, opts) do
    root = Keyword.get(opts, :root, Gatehouse.Config.root())
    lanes_cpu = drain_cpu(0)
    cgroup = Gatehouse.Budget.cpu_usage()

    cpu =
      if meter.cgroup && cgroup, do: div(cgroup - meter.cgroup, 1000), else: lanes_cpu

    containers =
      case {meter.containers, meter.containers && Gatehouse.Budget.container_cpu()} do
        {from, to} when is_integer(from) and is_integer(to) -> div(max(to - from, 0), 1000)
        _none -> nil
      end

    cpu = cpu + (containers || 0)

    slots = opts[:slots] || Process.whereis(:gatehouse_lane_slots)
    status = if slots, do: pool_status(slots), else: %{}
    wall = System.monotonic_time(:millisecond) - meter.wall

    stats = %{
      cpu_ms: cpu,
      wall_ms: wall,
      idle_queued_ms: (status[:idle_queued] || 0) - meter.idle_queued
    }

    targets = Settings.get(root).targets

    {verdict, data} =
      case step_load(stats, targets[:cpu_wall]) do
        {:warned, detail, data} -> {detail, data}
        {:ok, data} -> {nil, data}
      end

    data =
      if containers, do: Map.put(data, "container_cpu_seconds", div(containers, 1000)), else: data

    Mix.shell().info(
      "  CPU over wall #{data["cpu_wall"]} cores#{container_text(meter.containers, containers)}, " <>
        "#{data["idle_queued_seconds"]} s of idle cores beside waiting lanes"
    )

    data =
      case most_at_once(status) do
        nil ->
          data

        line ->
          Mix.shell().info(line)
          Map.put(data, "most_at_once", status.peak)
      end

    # testing/FR-1243: the queue's wall time against its bound.
    {verdicts, data} =
      case Process.delete(:gatehouse_queue_plan) do
        %{total_ms: total, longest_ms: longest} = plan when wall > 0 ->
          step = %{
            total_ms: total,
            longest_ms: longest,
            mean_lanes: ((status[:lane_ms] || 0) - meter.lane_ms) / wall,
            wall_ms: wall,
            load_factor: plan[:load_factor] || 1.0
          }

          {bound, line, more} = wall_bound(step, Keyword.get(targets, :wall_factor, 1.25))
          Mix.shell().info(line)

          {Enum.reject([verdict, bound == :warned && String.trim(line)], &(&1 in [nil, false])),
           Map.merge(data, more)}

        _none ->
          {List.wrap(verdict), data}
      end

    # testing/FR-1302: a red step's counts of what it did not start or rerun.
    Process.put(
      :gatehouse_step_stats,
      Map.merge(data, Process.delete(:gatehouse_red_stop) || %{})
    )

    case {Enum.join(verdicts, "\n"), result} do
      {"", result} -> result
      {detail, {:skipped, more}} -> {:skipped, more <> "\n" <> detail}
      {detail, {:warned, more}} -> {:warned, more <> "\n" <> detail}
      {detail, _ok} -> {:warned, detail}
    end
  end

  defp container_text(false, _ms), do: ""
  defp container_text(_from, nil), do: ", the container engine's CPU unread"
  defp container_text(_from, ms), do: ", #{div(ms, 1000)} s of it in containers"

  defp containers?({_name, _dir, _args, env}),
    do: List.keymember?(env, "GATEHOUSE_TIER_SCENARIOS", 0)

  defp containers?(_lane), do: false

  # A step's wall time against its bound (`testing/FR-1243`): the larger of
  # the predicted total over the mean admitted lanes and the longest item,
  # times `factor`, and never under a minute of fixed start cost;
  # `{:warned | :ok, line, data}`, `data` the `gate_step` fields. Public for
  # its test.
  @wall_floor_ms 60_000
  @doc false
  def wall_bound(
        %{total_ms: total, longest_ms: longest, mean_lanes: mean, wall_ms: wall} = step,
        factor
      ) do
    load = Map.get(step, :load_factor, 1.0)
    bound = max(round(max(total / max(mean, 1), longest) * factor * load), @wall_floor_ms)
    seconds = div(wall, 1000)
    bound_seconds = div(bound, 1000)

    line =
      "  wall time #{seconds} s actual against the #{bound_seconds} s bound: " <>
        "#{div(total, 1000)} s predicted over #{Float.round(mean / 1, 1)} mean lanes, " <>
        "the longest item #{div(longest, 1000)} s, times #{factor}#{load_text(load)}"

    data = %{"wall_seconds" => seconds, "wall_bound_seconds" => bound_seconds}
    {if(wall > bound, do: :warned, else: :ok), line, data}
  end

  defp overhead_text(ms) when ms >= 1000, do: "#{div(ms, 1000)} s of start overhead, "
  defp overhead_text(_ms), do: ""

  defp load_text(load) when load > 1.0, do: ", times the load factor #{Float.round(load, 1)}"
  defp load_text(_load), do: ""

  defp factor_text(load) when load > 1.0, do: " at load factor #{Float.round(load, 1)}"
  defp factor_text(_load), do: ""

  defp drain_cpu(sum) do
    receive do
      {:lane_cpu, ms} -> drain_cpu(sum + ms)
    after
      0 -> sum
    end
  end

  # A step's load verdict over `stats` (`cpu_ms`, `wall_ms`, `idle_queued_ms`)
  # and the `target` cores (`testing/FR-1242`): `{:warned, detail, data}` when
  # lanes waited beside idle cores and the ratio fell below the target, else
  # `{:ok, data}`; `data` the `gate_step` fields. Public for its test.
  @doc false
  def step_load(%{cpu_ms: cpu, wall_ms: wall, idle_queued_ms: idle_queued}, target) do
    ratio = if wall > 0, do: Float.round(cpu / wall, 1), else: 0.0
    seconds = div(max(idle_queued, 0), 1000)
    data = %{"cpu_wall" => ratio, "idle_queued_seconds" => seconds}

    if is_number(target) and seconds > 0 and ratio < target do
      {:warned,
       "CPU over wall #{ratio} cores, below the target of #{target}, with #{seconds} s of " <>
         "idle cores beside waiting lanes", data}
    else
      {:ok, data}
    end
  end

  defp pool_status(slots) do
    ref = make_ref()
    send(slots, {:status, self(), ref})

    receive do
      {^ref, status} -> status
    after
      1_000 -> %{}
    end
  end

  # The progress line: the `pending` lanes (`{name, pid}`) the pool `slots`
  # holds apart from those still waiting, and its idle cores
  # (`testing/FR-1242`), with the cores a weighted group is owed
  # (`testing/FR-1312`). Public for its test.
  @doc false
  def progress_line(slots, pending, elapsed) do
    case pool_status(slots) do
      %{held: held, idle: idle} = status ->
        {running, waiting} = Enum.split_with(pending, fn {_name, pid} -> pid in held end)
        blocked = Enum.filter(waiting, fn {_name, pid} -> pid in status.machine_wait end)
        detail = if blocked == [], do: "", else: "; machine slots: #{names(blocked)}"

        "  [#{elapsed}s] running: #{names(running)}; waiting: #{names(waiting)}" <>
          detail <> idle_text(status[:reading] || idle) <> wait_text(status[:wait])

      _none ->
        "  [#{elapsed}s] still running: #{names(pending)}"
    end
  end

  # testing/FR-1512: the board of the `pids` lanes over the pool `slots`, nil
  # without its status. Public for its test.
  @doc false
  def lane_board(slots, pids) do
    case pool_status(slots) do
      %{held: held, reading: reading} ->
        pending = Enum.filter(pids, &Process.alive?/1)
        running = Enum.count(pending, &(&1 in held))
        idle = with {idle, _owed} <- reading, do: idle
        %{running: running, waiting: length(pending) - running, idle: idle}

      _none ->
        nil
    end
  end

  defp names([]), do: "none"
  defp names(lanes), do: Enum.map_join(lanes, ", ", &elem(&1, 0))

  defp idle_text(nil), do: ""
  defp idle_text({idle, owed}), do: idle_text(idle) <> " (#{owed} owed)"
  defp idle_text(1), do: "; 1 idle core"
  defp idle_text(cores), do: "; #{cores} idle cores"

  # testing/FR-1420: the seat's load ceiling holding the queue's head.
  defp wait_text({:load_ceiling, reason}), do: "; held by #{reason}"
  defp wait_text(_other), do: ""

  defp run_lanes(lanes, selection, opts) do
    root = Keyword.get(opts, :root, Gatehouse.Config.root())
    if Keyword.get(opts, :compile, true), do: compile_shared_build(root)

    tmp = tmp_root()
    sweep_run_dirs(tmp)
    with_run_dir(tmp, &run_lanes(lanes, selection, opts, root, &1))
  end

  @run_dir_ttl_s 24 * 3600

  # coding-loop/FR-692: calls `fun` with a new run directory `gl-<os pid>-<n>` under `tmp`
  # and removes it when `fun` returns. A run that raises keeps it, so the "full log at"
  # paths it printed stay readable until `sweep_run_dirs/2` takes it.
  @doc false
  @spec with_run_dir(Path.t(), (Path.t() -> result)) :: result when result: term()
  def with_run_dir(tmp, fun) do
    dir = Path.join(tmp, "gl-#{Gatehouse.TempPath.unique()}")
    File.mkdir_p!(dir)
    result = fun.(dir)
    File.rm_rf(dir)
    result
  end

  # coding-loop/FR-692: removes each `gl-*` run directory under `tmp` last
  # changed more than 24 hours before `now` (Unix seconds), which a run that
  # died left; the directories removed. One this user cannot remove stays.
  # Public for its test.
  @doc false
  @spec sweep_run_dirs(Path.t(), integer()) :: [Path.t()]
  def sweep_run_dirs(tmp, now \\ System.os_time(:second)) do
    for dir <- Path.wildcard(Path.join(tmp, "gl-*")),
        {:ok, %File.Stat{type: :directory, mtime: mtime}} <- [File.lstat(dir, time: :posix)],
        mtime < now - @run_dir_ttl_s,
        match?({:ok, _}, File.rm_rf(dir)),
        not File.exists?(dir),
        do: dir
  end

  defp run_lanes(lanes, selection, opts, root, dir) do
    table = opts[:table]
    lanes = if table, do: call(table, :prepare, [lanes, dir], lanes), else: lanes

    # testing/FR-1229: each lane directory compiles once, and its lanes only read the build.
    # testing/FR-1329: `:built` is the held-back rerun, compiled by the first pass.
    # ⚠️ `--no-deps-check`, not `--no-compile`: under `--no-compile` a suite's own
    # `Mix.Task.run("compile")` compiles from the test's directory and drops the build.
    compile_lanes = Keyword.get(opts, :compile_lanes, true)
    compiled_once? = compile_lanes != false
    # testing/FR-1073: once a lane fails, a lane not yet started stays so.
    stop = Keyword.get_lazy(opts, :stop, fn -> :atomics.new(1, []) end)
    # testing/FR-1124: under an open build registry each directory compiles once its builds
    # are ready and its lanes start then.
    board = if compile_lanes == true, do: compile_dirs(lanes, root, table, stop)
    no_compile = if compiled_once?, do: ["--no-deps-check"], else: []

    started = System.monotonic_time(:second)
    peaks = self()
    rss_cap = Keyword.get_lazy(opts, :rss_cap, &Watch.cap/0)
    Mix.shell().info("Running #{Enum.map_join(lanes, ", ", &elem(&1, 0))} side by side")

    slots = lane_slots(table, opts[:slots])
    untracked = Watch.untracked(root)

    for {_name, app_dir, _args, _env} <- lanes,
        link <- Watch.loops(Path.join(Path.expand(app_dir, root), "tmp"), root) do
      File.rm(link)
      Mix.shell().info("  removed a link back into the checkout an earlier run left: #{link}")
    end

    # testing/FR-1328: the lanes that may still wait for a slot, so the stop withdraws them.
    {:ok, waiters} = Agent.start_link(fn -> [] end)
    keep_going? = Keyword.get_lazy(opts, :keep_going, &Gatehouse.Reds.keep_going?/0)
    reruns = Keyword.get_lazy(opts, :alone_reruns, &alone_reruns/0)
    until = Keyword.get_lazy(opts, :reruns_until, &reruns_until/0)
    alone_wall = Keyword.get_lazy(opts, :alone_wall, &alone_wall/0)

    progress =
      Keyword.get_lazy(opts, :progress_dir, fn ->
        Gatehouse.Config.env("GATEHOUSE_PROGRESS_DIR")
      end)

    partitions = partition_pool(lanes)
    plan = Process.get(:gatehouse_queue_plan)
    # testing/FR-1421: a full run's partition totals, merged per lane.
    totals = if opts[:full], do: LaneTotals.merging()
    rss_peaks = lane_peaks(Store.default(root))
    boots = Store.samples(Store.default(root), :boot)
    fallback = Gatehouse.Budget.cost("lane")

    {runs, _tasks} =
      lanes
      |> Enum.zip(Risk.after_lanes(lanes))
      |> Enum.with_index()
      |> Enum.map_reduce(%{}, fn {{{name, app_dir, lane_args, env}, after_lane}, index}, tasks ->
        log = Path.join(dir, "#{name}.log")
        tmp = lane_tmp(dir, index)
        File.mkdir_p!(tmp)
        share_build_lock(tmp)

        command =
          case lane_args do
            {:script, script} ->
              [script]

            args ->
              ["mix", "test" | with_max_cases(args, max_cases(table)) ++ compiled(table, app_dir)] ++
                no_compile
          end

        Mix.shell().info("  #{name}: #{Enum.join(command, " ")} in #{app_dir}, #{log}")

        lane_key = is_list(lane_args) && Affected.lane_key(app_dir, lane_args)

        before = after_lane && Map.fetch!(tasks, after_lane)
        planned = sized_cases(table)
        lane_cost = lane_cost(rss_peaks, app_dir, fallback)
        settle = lane_settle(boots, app_dir)

        {cost, scenarios} =
          scenario_cost(env, lane_cost, Gatehouse.HeavyRun.Turns.scenario_bytes())

        item = take_item(name, env, plan)
        take = {cost, scenarios, settle, item}
        compiled = {board, is_list(lane_args) && dir_key(app_dir, root, env)}

        stop_run = fn ->
          if not keep_going? do
            :atomics.compare_exchange(stop, 1, 0, index + 1)
            withdraw_waiters(waiters, slots)
          end
        end

        task =
          Task.async(fn ->
            slot =
              with :ok <- dir_compiled(compiled, before == nil && {slots, take}, stop, stop_run),
                   do: await_slot(before, slots, {lane_cost, nil, settle, item}, stop)

            command = with {:slot, cases} <- slot, do: resize(command, cases, planned)

            if not match?({:slot, _cases}, slot) or :atomics.get(stop, 1) != 0 or
                 (scenarios && FailFast.red()) do
              if match?({:slot, _cases}, slot), do: send(slots, {:give, self()})
              if totals, do: LaneTotals.merge(totals, name, :stopped)
              held_back(slot, log)
            else
              {env, partition} = take_partition(partitions, index, app_dir, env)
              # testing/FR-1419: the cases the lane starts with, after its resize.
              env = with_lane_cases(env, command)

              # testing/FR-901: the run's budget sizes its lanes, the machine's slots cap every run's.
              {began, {status, peak, watched}} =
                Gatehouse.HeavyRun.slot(
                  "lane #{name}",
                  fn seat ->
                    {System.monotonic_time(:millisecond),
                     Watch.cmd(
                       ["/bin/sh", "-c", ~S(exec "$@" >"$0" 2>&1), log | command],
                       [
                         cd: Path.expand(app_dir, root),
                         env:
                           [
                             {"TMPDIR", tmp <> "/"},
                             {"GATEHOUSE_LANE_RUN",
                              "#{name}-#{System.unique_integer([:positive])}"}
                             | seat ++ FailFast.lane_env(env)
                           ] ++
                             ports(table, env),
                         cpu: peaks,
                         leftovers: &send(peaks, {:leftovers, name, &1}),
                         usage: {slots, self()},
                         hwm: &record_peak(Store.default(root), app_dir, &1)
                       ],
                       rss_cap
                     )}
                  end,
                  &send(slots, {:machine_wait, self(), &1}),
                  root: root,
                  lane_cost: lane_cost
                )

              # testing/FR-1380: an item its tag filter left with no test passes with none.
              status = status |> OnlyTags.status(lane_args, log) |> cancelled(name, log)

              # Before the slot goes back, so the lane it admits sees it.
              if status not in [0, :not_started] do
                stop_run.()
                FailFast.trip("lane #{name}")
                FailFast.lane_red(name, first_failure(log))
                send(peaks, {:failed_at, name, System.monotonic_time()})
              end

              give_partition(partitions, app_dir, partition)
              send(slots, {:give, self()})
              send(peaks, {:peak, name, peak, watched})
              ms = System.monotonic_time(:millisecond) - began

              if totals do
                part = LaneTotals.full(name, app_dir, lane_args, env, log, ms, root)
                LaneTotals.merge(totals, name, part)
              else
                LaneTotals.print(opts[:gate], name, app_dir, lane_args, log, ms, root)
              end

              if status == 0 do
                record_lane(root, lane_key, ms)
                send(peaks, {:lane_ms, name, ms, Store.load_factor()})
                send(peaks, {:lane_start, %{name: name, dir: app_dir, wall_ms: ms, log: log}})
              end

              status
            end
          end)

        # ⚠️ A waiter before its take, so a stop withdraws every lane the pool has a take from.
        Agent.update(waiters, &[task.pid | &1])
        # testing/FR-1073: lanes ask for a slot in list order, so they start in it.
        if before == nil and board == nil, do: send(slots, take_message(task.pid, take))

        {{name, log, task}, Map.put(tasks, index, task.pid)}
      end)

    # ⚠️ Every take is in the pool's mailbox now, so this withdraws the ones a stop beat.
    if not keep_going? and :atomics.get(stop, 1) != 0, do: withdraw_waiters(waiters, slots)

    lane_pids = for {_name, _log, task} <- runs, do: task.pid

    # testing/FR-1512: the board while the lanes run, and while only their reruns do.
    {statuses, rerun_stop, not_rerun, known} =
      Gatehouse.HeavyRun.Board.publishing(fn -> lane_board(slots, lane_pids) end, fn ->
        statuses =
          runs
          |> Enum.map(fn {name, _log, task} -> {name, task} end)
          |> await_side_by_side(slots, started, [])
          |> Map.new()

        if board, do: raise_dir_failures(board)

        # testing/FR-1302: reruns alone in the order the lanes failed; under the
        # stop rule none after the first test that fails alone.
        order = failure_order(lanes, statuses)
        known = known_failures(order, table, root, dir)

        # testing/FR-1572: the alone reruns end by their own budget, from now, or by the run's rerun time.
        until = alone_until(until, alone_wall)

        rerun = fn name ->
          index = Enum.find_index(lanes, &(elem(&1, 0) == name))
          lane = assigned(partitions, index, Enum.at(lanes, index))
          paths = {root, dir, lane_tmp(dir, index)}

          status =
            retry_failures(
              lane,
              table,
              paths,
              {reruns, until, progress},
              known[name],
              statuses[name]
            )

          env_retry(lane, table, paths, status, {opts[:gate], rss_cap})
        end

        for name <- order,
            test <- known[name],
            do: Mix.shell().error("  #{name}: known failure, not rerun alone: #{test}")

        # testing/FR-1472: every failure is rerun, so the partitions rerun side by side.
        if keep_going? do
          reruns_at_once =
            order
            |> Task.async_stream(&{&1, rerun.(&1)},
              max_concurrency: max(at_once(table), 1),
              ordered: true,
              timeout: :infinity
            )
            |> Enum.map(fn {:ok, result} -> result end)

          {Map.merge(statuses, Map.new(reruns_at_once)), nil, [], known}
        else
          {statuses, rerun_stop, not_rerun} =
            Enum.reduce(order, {statuses, nil, []}, fn name, {statuses, rerun_stop, not_rerun} ->
              if rerun_stop do
                tests = failed_names(File.read!(Path.join(dir, "#{name}.log"))) -- known[name]
                {statuses, rerun_stop, not_rerun ++ for(test <- tests, do: {test, name})}
              else
                status = rerun.(name)

                stops? =
                  match?(
                    {:fails_alone, _, tests} when tests != [],
                    unknown(status, known[name])
                  )

                {Map.put(statuses, name, status), if(stops?, do: name), not_rerun}
              end
            end)

          {statuses, rerun_stop, not_rerun, known}
        end
      end)

    Agent.stop(partitions)
    Agent.stop(waiters)
    if totals, do: Agent.stop(totals)

    for {name, app_dir, _args, _env} <- lanes,
        {:ok, text} <- [File.read(Path.join(dir, "#{name}.log"))],
        do: FlakeLedger.record_unattributed(root, name, text, Path.expand(app_dir, root))

    {statuses, failed_files, base_note} = base_findings(root, lanes, statuses, dir, opts)
    {statuses, unrelated_note} = unrelated_reds(root, statuses, failed_files, runs, opts)
    base_note = notes(base_note, unrelated_note)
    Enum.each(runs, fn {name, log, _task} -> report_side_by_side(name, log, statuses[name]) end)
    check_predictions(root)
    StartOverhead.finish(Store.default(root), lane_starts([]))

    if selection,
      do:
        Gatehouse.Tests.SerialReport.print_step(
          selection.tests,
          root,
          Store.default(root),
          max_cases(table),
          opts[:gate]
        )

    held_back = for {name, _log, _task} <- runs, statuses[name] == :not_started, do: name

    # testing/FR-1006: a test that passes alone failed under load, and warns the run.
    under_load =
      for {name, _log, _task} <- runs,
          {:passes_alone, tests} <- [statuses[name]],
          test <- tests,
          do: failure_label(test, name)

    bugs =
      for {name, _log, _task} <- runs,
          {:fails_alone, _status, tests} <- [unknown(statuses[name], known[name])],
          test <- tests,
          do: failure_label(test, name)

    failed =
      for {name, _log, _task} <- runs,
          statuses[name] not in [0, :not_started],
          not match?({:passes_alone, _}, statuses[name]),
          not match?({:base, _}, statuses[name]),
          not match?({:quarantined, _}, statuses[name]),
          not match?({:env, _, _}, statuses[name]),
          do: name

    env_reds =
      for {name, _log, _task} <- runs,
          {:env, class, _status} <- [statuses[name]],
          do: "#{name}: env:#{class}"

    known = for name <- failed, test <- known[name], do: failure_label(test, name)

    misses = if selection, do: Affected.miss_lines(selection), else: []

    unrecorded =
      for {{name, log, _task}, lane} <- Enum.zip(runs, lanes),
          statuses[name] == 0,
          unrecorded?(root, lane, log),
          do: "#{name}: #{Settings.in_app(elem(lane, 1), "test/test_helper.exs")}"

    left =
      left_behind(root, lanes, untracked) ++ leftovers([]) ++ over_cap(root, rss_cap, statuses)

    Enum.each(misses, &Mix.shell().error("  " <> &1))

    cond do
      failed != [] ->
        stopper =
          case :atomics.get(stop, 1) do
            0 -> nil
            index -> elem(Enum.at(lanes, index - 1), 0)
          end

        Process.put(
          :gatehouse_red_stop,
          %{
            "not_started" => length(held_back),
            "not_rerun" => length(not_rerun),
            "fails_alone" => bugs ++ known
          }
          |> with_not_passed(not_passed(lanes, failed ++ held_back, selection))
        )

        Mix.raise(
          "the suite failed in: #{Enum.join(failed, ", ")}" <>
            partition_reruns(failed, lanes) <>
            fails_alone(bugs) <>
            first_errors(runs, failed) <>
            known_note(known) <>
            host_difference(root, runs, statuses, failed_files) <>
            not_started(held_back, stopper) <>
            not_rerun(not_rerun, rerun_stop) <>
            unclean(left) <>
            files_line(failed, failed_files)
        )

      env_reds != [] ->
        Mix.raise(
          "environment: #{Enum.join(env_reds, ", ")}, each failed again on its one rerun; " <>
            "the host's finding, not the tree's" <> unclean(left)
        )

      misses != [] ->
        Mix.raise("#{length(misses)} closure miss(es)" <> unclean(left))

      unrecorded != [] ->
        Mix.raise(
          "lanes passed and recorded no pass or skip; each helper starts ExUnit without " <>
            "Gatehouse.Tests.Recorder.attach():\n  " <>
            Enum.join(unrecorded, "\n  ") <> unclean(left)
        )

      left != [] ->
        Mix.raise(String.trim_leading(unclean(left)))

      held_back != [] ->
        FailFast.clear(for {name, _log, _task} <- runs, do: "lane #{name}")
        red = FailFast.red()
        back = Enum.filter(lanes, &(elem(&1, 0) in held_back))
        {heavy, rest} = Enum.split_with(back, &(red != nil and containers?(&1)))

        rest
        |> start_held_back(
          selection,
          Keyword.merge(Keyword.delete(opts, :stop),
            compile: false,
            compile_lanes: :built,
            alone_reruns: reruns,
            reruns_until: until,
            metered: false
          )
        )
        |> under_load(under_load, reruns)
        |> base_warned(base_note)
        |> red_elsewhere(heavy, red)

      true ->
        :ok |> under_load(under_load, reruns) |> base_warned(base_note)
    end
  end

  defp start_held_back([], _selection, _opts), do: :ok

  defp start_held_back(lanes, selection, opts) do
    names = Enum.map_join(lanes, ", ", &elem(&1, 0))
    Mix.shell().info("  every failed test passes alone; starting #{names}")
    run(lanes, selection, opts)
  end

  defp red_elsewhere(result, [], _red), do: result

  defp red_elsewhere(result, lanes, red) do
    names = Enum.map_join(lanes, ", ", &elem(&1, 0))
    line = "not run, the gate is red in #{red} (GATEHOUSE_KEEP_GOING=1 runs them): #{names}"
    Mix.shell().error("  " <> line)

    case result do
      {_status, more} -> {:skipped, line <> "\n" <> more}
      _ok -> {:skipped, line}
    end
  end

  # testing/FR-1123: a tier lane whose every failure is a scenario the gate's
  # red cancelled did not run it.
  defp cancelled(0, _name, _log), do: 0

  defp cancelled(status, name, log) do
    text = File.read!(log)
    note = Regex.escape(Gatehouse.HeavyRun.cancelled_note())

    case Regex.scan(~r/^#{note} .+$/m, text) do
      [] ->
        status

      lines ->
        for [line] <- lines, do: Mix.shell().error("  #{name}: #{line}")
        if length(failed_names(text)) > length(lines), do: status, else: :not_started
    end
  end

  defp first_failure(log) do
    case File.read(log) do
      {:ok, text} -> text |> failed_names() |> List.first()
      {:error, _reason} -> nil
    end
  end

  defp with_not_passed(stats, nil), do: stats
  defp with_not_passed(stats, files), do: Map.put(stats, "not_passed", files)

  # testing/FR-1422: the selected test files of `names`, nil unless every one
  # of those lanes names its files.
  defp not_passed(_lanes, _names, nil), do: nil

  defp not_passed(lanes, names, selection) do
    files =
      for {name, dir, args, _env} <- lanes, name in names do
        files =
          if is_list(args),
            do:
              for(
                arg <- args,
                is_binary(arg),
                String.ends_with?(arg, ".exs"),
                do: Settings.in_app(dir, arg)
              ),
            else: []

        if files != [] and Enum.all?(files, &(&1 in selection.tests)), do: files
      end

    if files != [] and nil not in files, do: files |> List.flatten() |> Enum.uniq()
  end

  # testing/FR-1496: a failed lane whose every failed test file the base's newest
  # nightly failed too, outside the diff's closures, is a base finding.
  defp base_findings(root, lanes, statuses, dir, opts) do
    files =
      for {name, app_dir, _args, _env} <- lanes,
          status = statuses[name],
          status not in [0, :not_started, nil],
          not match?({:passes_alone, _}, status),
          into: %{},
          do: {name, failed_files(app_dir, status, Path.join(dir, "#{name}.log"))}

    case Nightly.base_findings(root, files |> Map.values() |> Enum.concat() |> Enum.uniq(), opts) do
      nil ->
        {statuses, files, nil}

      {record, findings} ->
        base = for {name, [_ | _] = fs} <- files, Enum.all?(fs, &(&1 in findings)), do: name
        named = files |> Map.take(base) |> Map.values() |> Enum.concat() |> Enum.uniq()

        note =
          if named != [],
            do:
              "base findings: #{Enum.join(named, ", ")}, failed in the nightly #{record.sha} " <>
                "of the base too, log #{record.log}"

        {Enum.reduce(base, statuses, &Map.update!(&2, &1, fn status -> {:base, status} end)),
         files, note}
    end
  end

  # testing/FR-2080: a lane whose every red file is quarantined passes with a note.
  defp unrelated_reds(root, statuses, files, runs, opts) do
    red = for {name, log, _task} <- runs, red_lane?(statuses[name]), do: {name, log}

    reds =
      for {name, log} <- red,
          file <- Map.get(files, name, []),
          into: %{},
          do: {file, first_error(lane_log(log)) || ""}

    tree = if reds != %{}, do: Gatehouse.Gates.tree_hash(root)

    if tree do
      base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)
      reached = UnrelatedReds.reached(root, Map.keys(reds), base)
      held = MapSet.new(UnrelatedReds.judge(Store.default(root), tree, reds, reached).quarantined)

      quarantined =
        for {name, _log} <- red,
            [_ | _] = fs <- [Map.get(files, name, [])],
            Enum.all?(fs, &MapSet.member?(held, &1)),
            do: name

      note =
        if MapSet.size(held) > 0,
          do:
            "quarantined, red on unrelated trees: " <>
              Enum.map_join(held, ", ", &"#{&1} (#{UnrelatedReds.item(&1)})")

      {Enum.reduce(quarantined, statuses, &Map.update!(&2, &1, fn s -> {:quarantined, s} end)),
       note}
    else
      {statuses, nil}
    end
  end

  defp red_lane?(status),
    do:
      status not in [0, :not_started, nil] and
        not match?({tag, _} when tag in [:passes_alone, :base], status) and
        not match?({:env, _, _}, status)

  defp notes(nil, note), do: note
  defp notes(note, nil), do: note
  defp notes(one, two), do: one <> "\n" <> two

  defp failed_files(app_dir, status, log) do
    tests =
      case status do
        {:fails_alone, _status, tests} -> tests
        _status -> log |> File.read!() |> failures() |> elem(0)
      end

    for test <- tests,
        String.ends_with?(test, ".exs") or test =~ ~r/\.exs:\d+$/,
        uniq: true,
        do: Settings.in_app(app_dir, String.replace(test, ~r/:\d+$/, ""))
  end

  defp files_line(failed, files) do
    case failed |> Enum.flat_map(&Map.get(files, &1, [])) |> Enum.uniq() do
      [] -> ""
      named -> "\n" <> Nightly.files_line(named)
    end
  end

  defp base_warned(result, nil), do: result
  defp base_warned({status, more}, note), do: {status, note <> "\n" <> more}
  defp base_warned(_ok, note), do: {:warned, note}

  # testing/FR-1421: the command that reruns each failed partition alone.
  defp partition_reruns(failed, lanes) do
    for name <- failed,
        {^name, app_dir, args, env} <- lanes,
        command = LaneTotals.rerun(args, env),
        into: "",
        do: "\nrerun: #{command} (#{name}, in #{if app_dir == "", do: ".", else: app_dir})"
  end

  # testing/FR-1500: how this host differs from the one that last passed the file.
  defp host_difference(root, runs, statuses, files) do
    store = Store.default(root)
    here = Gatehouse.Tests.HostEnvironment.capture(root)

    for {name, _log, _task} <- runs,
        match?({:fails_alone, _, _}, statuses[name]),
        file <- Map.get(files, name, []),
        recorded = Store.environment(store, file),
        [_ | _] = lines <- [Gatehouse.Tests.HostEnvironment.differences(recorded, here)],
        into: "",
        do: "\nhost differs from the last pass of #{file}: " <> Enum.join(lines, "; ")
  end

  defp fails_alone([]), do: ""
  defp fails_alone(tests), do: "\nfails alone: " <> Enum.join(tests, ", ")

  # The first failure of each failed lane, its location and its first message lines,
  # so a summary names the error without the lane log.
  defp first_errors(runs, failed) do
    for {name, log, _task} <- runs,
        name in failed,
        line = first_error(lane_log(log)),
        line != nil,
        into: "",
        do: "\nfirst error (#{name}): " <> line
  end

  @doc false
  def first_error(text) do
    case Regex.run(
           ~r/^\s+\d+\) (?:test|property) .*\n\s+(\S+_test\.exs:\d+)\n((?:[ \t]+\S.*\n?)+)/m,
           text
         ) do
      [_, location, body] ->
        message =
          body
          |> String.split("\n", trim: true)
          |> Enum.map(&String.trim/1)
          |> Enum.take_while(&(not String.starts_with?(&1, "stacktrace:")))
          |> Enum.reject(&String.starts_with?(&1, "code:"))
          |> Enum.take(3)
          |> Enum.join(" / ")

        location <> ": " <> String.slice(message, 0, 300)

      _ ->
        nil
    end
  end

  defp known_note([]), do: ""
  defp known_note(tests), do: "\nknown failure: " <> Enum.join(tests, ", ")

  # testing/FR-1509: the failed tests of each lane in `names` the table knows; a
  # location several tests share is known when it knows each of them.
  defp known_failures([], _table, _root, _dir), do: %{}

  defp known_failures(names, table, root, dir) do
    listed = MapSet.new(call(table, :known_failures, [root], []))

    Map.new(names, fn name ->
      known =
        dir
        |> Path.join("#{name}.log")
        |> lane_log()
        |> test_failures()
        |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))
        |> Enum.filter(fn {location, tests} ->
          file = String.replace(location, ~r/:\d+$/, "")
          Enum.all?(tests, &MapSet.member?(listed, "#{file}: #{&1}"))
        end)

      {name, Enum.map(known, &elem(&1, 0))}
    end)
  end

  defp lane_log(path) do
    case File.read(path) do
      {:ok, text} -> text
      {:error, :enoent} -> ""
    end
  end

  defp unknown({:fails_alone, status, tests}, known), do: {:fails_alone, status, tests -- known}
  defp unknown(status, _known), do: status

  defp under_load(result, [], _reruns), do: result

  defp under_load(result, tests, reruns) do
    detail =
      "passes alone: #{Enum.join(tests, ", ")}; each failed under load and passed " <>
        "#{reruns} reruns alone"

    case result do
      {status, more} -> {status, detail <> "\n" <> more}
      _ok -> {:warned, detail}
    end
  end

  # testing/FR-1244: each passed lane of the queue writes its prediction row,
  # and the step names a lane past `tests: [targets: [prediction_factor:]]`.
  defp check_predictions(root) do
    checks = Map.get(Process.get(:gatehouse_queue_plan) || %{}, :lanes, %{})
    factor = Keyword.get(Settings.get(root).targets || [], :prediction_factor, 2)

    for line <- prediction_lines(Store.default(root), checks, lane_times([]), factor),
        do: Mix.shell().info(line)
  end

  # testing/FR-1362: each lane's prediction row, written with the lane's load factor, and
  # the misses of its actual time divided by that factor. `times` is `[{name, ms, factor}]`.
  @doc false
  def prediction_lines(store, checks, times, factor) do
    lanes =
      for {name, ms, load} <- times, check = checks[name], check != nil do
        Prediction.record(store, check.dir, check.base_ms, check.predicted_ms, ms, load)
        Map.merge(check, %{name: name, actual_ms: round(ms / load)})
      end

    Prediction.misses(lanes, factor)
  end

  defp lane_times(acc) do
    receive do
      {:lane_ms, name, ms, load} -> lane_times([{name, ms, load} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # testing/FR-1332: the passed lanes' wall times, for the start overhead.
  defp lane_starts(acc) do
    receive do
      {:lane_start, item} -> lane_starts([item | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp record_lane(root, lane_key, ms) when is_binary(lane_key) do
    Store.record_duration(Store.default(root), lane_key, :lane, ms)
  end

  defp record_lane(_root, _lane_key, _ms), do: :ok

  defp not_started([], _stopper), do: ""

  defp not_started(names, stopper) do
    "\nnot started after the first failure#{if stopper, do: ", in #{stopper}"} " <>
      "(GATEHOUSE_KEEP_GOING=1 starts every lane): " <> Enum.join(names, ", ")
  end

  @doc false
  # testing/FR-1331: a failed test of a merged item names its file's own rank.
  def failure_label(test, name) do
    checks = Map.get(Process.get(:gatehouse_queue_plan) || %{}, :lanes, %{})
    file = test |> String.split(":") |> hd()

    case checks[name] do
      %{merged: true, ranks: %{^file => rank}} -> "#{test} (#{name}, rank #{rank})"
      _other -> "#{test} (#{name})"
    end
  end

  defp not_rerun([], _stopper), do: ""

  defp not_rerun(tests, stopper) do
    "\nnot rerun after #{stopper} failed alone (GATEHOUSE_KEEP_GOING=1 reruns every failure): " <>
      Enum.map_join(tests, ", ", fn {test, lane} -> failure_label(test, lane) end)
  end

  defp failure_order(lanes, statuses) do
    ended = failed_at([]) |> Enum.sort_by(&elem(&1, 1)) |> Enum.map(&elem(&1, 0))

    rest =
      for {name, _dir, _args, _env} <- lanes,
          statuses[name] not in [0, :not_started],
          name not in ended,
          do: name

    Enum.filter(ended, &(statuses[&1] not in [0, :not_started])) ++ rest
  end

  defp failed_at(acc) do
    receive do
      {:failed_at, name, at} -> failed_at([{name, at} | acc])
    after
      0 -> acc
    end
  end

  defp failed_names(text) do
    {tests, modules} = failures(text)
    tests ++ modules
  end

  defp failures(text) do
    tests = for {_name, location} <- test_failures(text), uniq: true, do: location

    modules =
      for [_, module] <- Regex.scan(~r/^\s+\d+\) ([\w.]+): failure on setup_all/m, text),
          uniq: true,
          do: module

    {tests, modules}
  end

  # Each failed test a lane's log names, `{name, location}`.
  defp test_failures(text) do
    for [_, name, location] <-
          Regex.scan(~r/^\s+\d+\) ((?:test|property) .*)\n\s+(\S+_test\.exs:\d+)$/m, text),
        do: {String.replace(name, ~r/ \(\S+\)$/, ""), location}
  end

  # testing/FR-1328: a lane that waits for its slot is withdrawn from the pool
  # the moment the run stops, and one that finds the stop set asks for none.
  # `{:slot, cases}` once admitted, `:stopped` when it will not run, and
  # `{:pool_down, reason}` when the pool ended, so no lane waits on a dead one.
  @doc false
  def await_slot(before, slots, take, stop) do
    with :ok <- take_after(before, slots, take, stop) do
      pool = Process.monitor(slots)

      slot =
        receive do
          {:slot, cases} -> {:slot, cases}
          {:lane_stop, :withdrawn} -> :stopped
          {:DOWN, ^pool, :process, _pid, reason} -> {:pool_down, reason}
        end

      Process.demonitor(pool, [:flush])
      slot
    end
  end

  # The status of a lane that did not run: failed when its pool ended.
  defp held_back({:pool_down, reason}, log) do
    File.write!(log, "not run: the lane pool ended: #{inspect(reason)}\n")
    1
  end

  defp held_back(_slot, _log), do: :not_started

  # ⚠️ The pool is shared: these pids are this run's own.
  defp withdraw_waiters(waiters, slots) do
    for pid <- Agent.get(waiters, & &1), do: send(slots, {:withdraw, pid, :lane_stop})
    :ok
  end

  # A lane that shares its directory, partition and arguments with an
  # earlier one asks for its slot once that one has finished.
  defp take_after(nil, _slots, _take, _stop), do: :ok

  defp take_after(before, slots, take, stop) do
    ref = Process.monitor(before)

    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    end

    if :atomics.get(stop, 1) != 0 do
      :stopped
    else
      send(slots, take_message(self(), take))
      # A stop between the check and the take: the pool handles them in order.
      if :atomics.get(stop, 1) != 0, do: send(slots, {:withdraw, self(), :lane_stop})
      :ok
    end
  end

  defp take_message(lane, {cost, scenarios, settle, item}) when item != %{},
    do: {:take, lane, cost, :sized, scenarios, settle, item}

  defp take_message(lane, take),
    do: {:take, lane, elem(take, 0), :sized, elem(take, 1), elem(take, 2)}

  # What the pool orders and bounds a lane's item by (`testing/FR-1360`, `testing/FR-1508`).
  defp take_item(name, env, plan) do
    bound =
      for at_once <- List.wrap(Risk.machine_global(env)),
          into: %{},
          do: {:machine_global, at_once}

    case plan do
      %{step: step, lanes: lanes} ->
        check = Map.get(lanes, name, %{})

        Map.merge(bound, %{
          step: step,
          plan: Map.take(plan, [:total_ms, :longest_ms, :long_pole]),
          rank: check[:rank],
          ms: check[:predicted_ms]
        })

      _unplanned ->
        bound
    end
  end

  # testing/FR-1305: a lane's peak resident bytes, its OS process's `VmHWM`,
  # are kept per directory beside its durations, the last five, and their
  # median is that directory's lane cost; a directory without a row costs
  # `fallback`, the `unit:lane` baseline. Public for their test.
  @doc false
  def record_peak(store, app_dir, bytes) when is_integer(bytes) and bytes > 0,
    do: Store.record_duration(store, app_dir, :peak, bytes)

  def record_peak(_store, _app_dir, _bytes), do: :ok

  @doc false
  def lane_peaks(store), do: Store.durations(store, :peak)

  @doc false
  def lane_cost(peaks, app_dir, fallback), do: Map.get(peaks, app_dir, fallback)

  # testing/FR-1492: a lane's settle window, the longest start overhead kept
  # for its directory (`boots`, `Store.samples/2` of `:boot`), nil before any.
  @doc false
  def lane_settle(boots, app_dir),
    do: boots |> Map.get(app_dir) |> List.wrap() |> Enum.max(fn -> nil end)

  # testing/FR-1243, design D3: the partition numbers each directory's
  # running items hold, the fixed ones its lanes name held throughout.
  defp partition_pool(lanes) do
    fixed =
      for {_name, dir, args, env} <- lanes,
          is_list(args),
          {_, value} when is_binary(value) <- [List.keyfind(env, "MIX_TEST_PARTITION", 0)],
          {number, ""} <- [Integer.parse(value)],
          reduce: %{} do
        held ->
          numbers = MapSet.new([number | Enum.to_list(1..(Risk.machine_global(env) || 0)//1)])
          Map.update(held, dir, numbers, &MapSet.union(&1, numbers))
      end

    {:ok, pool} = Agent.start_link(fn -> %{held: fixed, global: %{}, assigned: %{}} end)
    pool
  end

  defp take_partition(pool, index, dir, env) do
    set =
      case List.keyfind(env, "MIX_TEST_PARTITION", 0) do
        {_, value} when is_binary(value) ->
          cond do
            value == Risk.pooled() -> :held
            Risk.machine_global(env) -> :global
            true -> nil
          end

        _unset ->
          nil
      end

    if set do
      number =
        Agent.get_and_update(pool, fn state ->
          held = Map.get(state[set], dir, MapSet.new())
          number = Enum.find(Stream.iterate(1, &(&1 + 1)), &(not MapSet.member?(held, &1)))
          state = put_in(state[set][dir], MapSet.put(held, number))
          {number, put_in(state.assigned[index], number)}
        end)

      env = List.keystore(env, "MIX_TEST_PARTITION", 0, {"MIX_TEST_PARTITION", "#{number}"})
      {env, {set, number}}
    else
      {env, nil}
    end
  end

  defp give_partition(_pool, _dir, nil), do: :ok

  defp give_partition(pool, dir, {set, number}),
    do: Agent.update(pool, &update_in(&1, [set, dir], fn held -> MapSet.delete(held, number) end))

  defp assigned(pool, index, {name, dir, args, env} = lane) do
    case Agent.get(pool, & &1.assigned[index]) do
      nil ->
        lane

      number ->
        {name, dir, args,
         List.keystore(env, "MIX_TEST_PARTITION", 0, {"MIX_TEST_PARTITION", "#{number}"})}
    end
  end

  # A green lane given a run file whose log counts a passing test and whose
  # files' keys hold no pass, part pass or skip: its helper left the
  # recorder out (`testing/FR-1040`).
  defp unrecorded?(root, {_name, app_dir, args, env}, log) when is_list(args) do
    with {_, run} <- List.keyfind(env, "GATEHOUSE_TEST_PASSES", 0),
         true <- passed_tests(log) > 0 do
      %{store: store, keys: keys} = run_file(run)
      dir = Path.expand(app_dir, root)
      named = for arg <- args, String.ends_with?(arg, ".exs"), do: Path.expand(arg, dir)

      not Enum.any?(keys, fn {file, key} ->
        Affected.in_dir?(file, dir) and (named == [] or file in named) and
          Enum.any?(
            [key, key <> ".plain", key <> ".global"],
            &(Store.passed?(store, &1) or Store.skipped?(store, &1))
          )
      end)
    else
      _ -> false
    end
  end

  defp unrecorded?(_root, _lane, _log), do: false

  defp passed_tests(log) do
    case log |> File.read!() |> then(&Regex.scan(~r/^Result: (\d+)(?:\/\d+)? passed/m, &1)) do
      [] -> 0
      results -> results |> List.last() |> List.last() |> String.to_integer()
    end
  end

  defp unclean([]), do: ""

  defp unclean(left),
    do: "\nthe lanes left the machine or checkout unclean:\n  " <> Enum.join(left, "\n  ")

  defp left_behind(root, lanes, before) do
    files =
      for path <- Enum.sort(MapSet.difference(Watch.untracked(root), before)),
          do: "#{path}: a test wrote it into the checkout; build under System.tmp_dir!/0"

    links =
      for {_name, app_dir, _args, _env} <- lanes,
          link <- Watch.loops(Path.join(Path.expand(app_dir, root), "tmp"), root),
          do: "#{link}: links back into the checkout"

    files ++ links
  end

  # testing/FR-1523: each process a lane left running, as Watch found it.
  defp leftovers(acc) do
    receive do
      {:leftovers, name, found} ->
        lines =
          for %{pid: pid, command: command, cwd: cwd} <- found,
              do: "#{name}: left pid #{pid} running: #{command} (in #{cwd})"

        leftovers(acc ++ lines)
    after
      0 -> acc
    end
  end

  # testing/FR-904 names a lane killed over its cap; a lane whose testing/FR-1615
  # rerun then passed is green (FR-1615/S1), so its first kill is not reported.
  defp over_cap(root, cap, statuses) do
    peaks = collect_peaks([])
    top = peaks |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 0 end)
    if top > 0, do: Gatehouse.Memory.record_unit(root, "lane", top)

    for {name, peak, :killed} <- peaks,
        statuses[name] != 0,
        do:
          "#{name}: killed at #{div(peak, 1024 * 1024)} MB RSS, over its cap of #{div(cap, 1024 * 1024)} MB"
  end

  defp collect_peaks(acc) do
    receive do
      {:peak, name, peak, watched} -> collect_peaks([{name, peak, watched} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp retry_failures(
         {name, app_dir, args, env},
         table,
         {root, dir, tmp},
         {reruns, until, progress},
         known,
         status
       )
       when status != 0 and is_list(args) do
    text = File.read!(Path.join(dir, "#{name}.log"))
    cd = Path.expand(app_dir, root)
    compiled = compiled(table, app_dir)

    {tests, modules} = failures(text)
    tests = tests -- known

    modules =
      for module <- modules,
          do:
            {module,
             for(
               {files, 0} <- [
                 System.cmd("git", ["grep", "-l", "defmodule #{module} do", "--", "test"], cd: cd)
               ],
               file <- String.split(files, "\n", trim: true),
               do: file
             )}

    files = modules |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq()
    failed = tests ++ files

    if (failed != [] or known != []) and length(failed) <= 10 and not warned?(compiled, text) and
         not List.keymember?(modules, [], 1) do
      alone = Path.join(dir, "#{name}-alone.log")

      if failed != [],
        do:
          Mix.shell().info(
            "  #{name}: rerunning #{length(failed)} failed test(s) alone, up to #{reruns} times each, #{alone}"
          )

      File.rm(alone)

      boot = fn command ->
        part = alone <> ".part"

        {_out, alone_status} =
          System.cmd(
            "/bin/sh",
            ["-c", ~S(exec "$@" >"$0" 2>&1), part, "mix" | command ++ ["--trace" | compiled]],
            cd: cd,
            env: [{"TMPDIR", tmp <> "/"} | ports(table, env)]
          )

        output = File.read!(part)
        File.write!(alone, output, [:append])
        File.rm(part)
        {alone_status, output}
      end

      mark = mark_pending(progress, name, failed)

      verdicts =
        try do
          boot
          |> rerun_verdicts(args, tests, {files, modules}, {reruns, until})
          |> ran_verdicts(failed_names_at(text), alone)
        after
          if mark, do: File.rm(mark)
        end

      for {test, verdict} <- verdicts, do: report_alone(name, test, verdict, reruns)

      FlakeLedger.record_passes(root, name, text, cd, for({test, :passes} <- verdicts, do: test))

      case {known ++ for({test, {:fails, _rerun}} <- verdicts, do: test),
            Enum.any?(verdicts, &held?/1)} do
        {[], false} -> {:passes_alone, failed}
        {[], true} -> status
        {bugs, _late} -> {:fails_alone, status, bugs}
      end
    else
      status
    end
  end

  defp retry_failures(_lane, _table, _paths, _reruns, _known, status), do: status

  # testing/FR-1615: a lane red of a named environment class runs once more, whole.
  # The rerun runs under the lane RSS cap (testing/FR-904), so a lane killed over
  # it twice stays red.
  defp env_retry({name, app_dir, lane_args, env}, table, {root, dir, tmp}, status, {gate, cap}) do
    again = Path.join(dir, "#{name}-env.log")

    command =
      case lane_args do
        {:script, script} -> [script]
        args -> ["mix", "test" | args ++ compiled(table, app_dir)]
      end

    rerun = fn ->
      Mix.shell().info("  #{name}: rerunning once for an environment class, #{again}")

      {again_status, _peak, _watched} =
        Watch.cmd(
          ["/bin/sh", "-c", ~S(exec "$@" >"$0" 2>&1), again | command],
          [
            cd: Path.expand(app_dir, root),
            env: [{"TMPDIR", tmp <> "/"} | FailFast.lane_env(env)] ++ ports(table, env)
          ],
          cap
        )

      {again_status, lane_log(again)}
    end

    log =
      case status do
        {:fails_alone, _status, _tests} -> lane_log(Path.join(dir, "#{name}-alone.log"))
        _ -> lane_log(Path.join(dir, "#{name}.log"))
      end

    Gatehouse.EnvClass.retry(status, log, rerun,
      root: root,
      step: gate || "test",
      slice: name,
      loaded: fn -> load_reader(root).() != nil end
    )
  end

  defp held?({_subject, :late}), do: true
  defp held?({_subject, {:not_rerun, _failed, _ran}}), do: true
  defp held?(_verdict), do: false

  # testing/FR-1612: a passed rerun of a location counts only when its `--trace`
  # lines name every test the lane failed there; else `{:not_rerun, failed, ran}`.
  defp ran_verdicts(verdicts, failed_at, alone) do
    ran =
      case File.read(alone) do
        {:ok, output} -> ran_tests(output)
        {:error, _reason} -> []
      end

    for {subject, verdict} <- verdicts do
      failed = Map.get(failed_at, subject, [])

      if verdict == :passes and failed -- ran != [],
        do: {subject, {:not_rerun, failed, ran}},
        else: {subject, verdict}
    end
  end

  defp failed_names_at(text),
    do: Enum.group_by(test_failures(text), &elem(&1, 1), &elem(&1, 0))

  defp ran_tests(output) do
    for [_, name] <-
          Regex.scan(
            ~r/^[ \t]*\* ((?:test|property|doctest) .*?)(?: \([\d.]+m?s\))? \[L#\d+\]/m,
            output
          ),
        uniq: true,
        do: name
  end

  # testing/FR-1471: the failed tests rerun in one boot, the files whose `setup_all`
  # failed in another. A boot ends at its first red round, so the tests it did not
  # name boot again for the rounds left, and a boot that names no failed test
  # falls back to one boot a test. No boot starts once `until` is past
  # (`deployment/FR-1679`). `[{subject, :passes | :late | {:fails, round}}]`.
  defp rerun_verdicts(boot, args, tests, {files, modules}, {reruns, until}) do
    located = batch_verdicts(boot, args, tests, :tests, {modules, {reruns, until}, 0})
    whole = batch_verdicts(boot, args, files, :files, {modules, {reruns, until}, 0})
    located ++ whole
  end

  defp batch_verdicts(_boot, _args, [], _kind, _rounds), do: []

  defp batch_verdicts(boot, args, subjects, kind, {modules, {reruns, until}, done}) do
    if late?(until),
      do: for(subject <- subjects, do: {subject, :late}),
      else: boot_batch(boot, args, subjects, kind, {modules, {reruns, until}, done})
  end

  defp boot_batch(boot, args, subjects, kind, {modules, {reruns, until}, done}) do
    left = reruns - done
    {status, output} = boot.(batch_command(args, subjects, kind, left))
    rounds = max(Regex.scan(~r/^Running ExUnit with seed/m, output) |> length(), 1)
    failed = failed_subjects(output, subjects, kind, modules)

    cond do
      status == 0 ->
        for subject <- subjects, do: {subject, :passes}

      failed == [] ->
        single_verdicts(boot, args, subjects, kind, {reruns, until})

      true ->
        red = for subject <- failed, do: {subject, {:fails, done + rounds}}
        rest = subjects -- failed

        if rest == [] or done + rounds >= reruns,
          do: red ++ for(subject <- rest, do: {subject, :passes}),
          else:
            red ++
              batch_verdicts(boot, args, rest, kind, {modules, {reruns, until}, done + rounds})
    end
  end

  defp batch_command(args, subjects, kind, left) do
    repeat = if left > 1, do: ["--repeat-until-failure", "#{left - 1}"], else: []

    [command] =
      if kind == :tests,
        do: retry_commands(args, subjects, []),
        else: retry_commands(args, [], subjects)

    ["test" | rest] = command
    ["test" | repeat ++ rest]
  end

  defp failed_subjects(output, subjects, :tests, _modules) do
    {tests, _modules} = failures(output)
    Enum.filter(subjects, &(&1 in tests))
  end

  defp failed_subjects(output, subjects, :files, modules) do
    {tests, failed} = failures(output)

    by_module = Map.new(modules)

    named =
      Enum.flat_map(failed, &Map.get(by_module, &1, [])) ++
        Enum.map(tests, &(&1 |> String.split(":") |> hd()))

    Enum.filter(subjects, &(&1 in named))
  end

  # One boot a subject, each rerun alone until one fails.
  defp single_verdicts(boot, args, subjects, kind, {reruns, until}) do
    commands =
      if kind == :tests,
        do: alone_commands(args, subjects, []),
        else: alone_commands(args, [], subjects)

    for {subject, command} <- commands do
      verdict =
        Enum.find_value(1..reruns, :passes, fn rerun ->
          cond do
            late?(until) -> :late
            elem(boot.(command), 0) != 0 -> {:fails, rerun}
            true -> nil
          end
        end)

      {subject, verdict}
    end
  end

  defp report_alone(name, test, {:fails, rerun}, reruns),
    do: Mix.shell().error("  #{name}: fails alone on rerun #{rerun} of #{reruns}: #{test}")

  defp report_alone(name, test, :passes, reruns),
    do: Mix.shell().error("  #{name}: passes alone #{reruns} times, failed under load: #{test}")

  defp report_alone(name, test, {:not_rerun, failed, ran}, _reruns),
    do:
      Mix.shell().error(
        "  #{name}: not rerun: #{test} ran #{length(failed) - length(failed -- ran)} of " <>
          "#{length(failed)} failed tests " <>
          "(ran: #{listed(ran)}; not run: #{listed(failed -- ran)}); the lane stays failed"
      )

  defp report_alone(name, test, :late, _reruns),
    do:
      Mix.shell().error(
        "  #{name}: not rerun alone, the rerun time GATEHOUSE_RERUNS_UNTIL is up; the lane stays failed: #{test}"
      )

  defp listed([]), do: "none"
  defp listed(names), do: Enum.join(names, ", ")

  defp late?(nil), do: false
  defp late?(until), do: System.os_time(:second) >= until

  @doc false
  # The Unix time after which no alone rerun starts (deployment/FR-1679): `GATEHOUSE_RERUNS_UNTIL`
  # when a positive integer, else no limit.
  @spec reruns_until(String.t() | nil) :: pos_integer() | nil
  def reruns_until(setting \\ Gatehouse.Config.env("GATEHOUSE_RERUNS_UNTIL")) do
    case setting && Integer.parse(setting) do
      {until, ""} when until > 0 -> until
      _unset -> nil
    end
  end

  @alone_wall_s 900

  @doc false
  # The seconds a run's alone reruns may take from their start (testing/FR-1572):
  # `GATEHOUSE_ALONE_WALL_S` when a positive integer, else 900.
  @spec alone_wall(String.t() | nil) :: pos_integer()
  def alone_wall(setting \\ Gatehouse.Config.env("GATEHOUSE_ALONE_WALL_S")) do
    case setting && Integer.parse(setting) do
      {seconds, ""} when seconds > 0 -> seconds
      _unset -> @alone_wall_s
    end
  end

  @doc false
  # The time after which no alone rerun starts: the run's rerun time
  # (deployment/FR-1679) or the alone budget from now (testing/FR-1572), the earlier.
  @spec alone_until(pos_integer() | nil, pos_integer()) :: pos_integer()
  def alone_until(until, wall) do
    own = System.os_time(:second) + wall
    if until, do: min(until, own), else: own
  end

  # testing/FR-1572: the lane's pending alone reruns, one per line in `alone-NAME`
  # of `dir`, so the lane gate's wall can tell an overload from a red.
  defp mark_pending(nil, _name, _failed), do: nil
  defp mark_pending(_dir, _name, []), do: nil

  defp mark_pending(dir, name, failed) do
    mark = Path.join(dir, "alone-#{name}")

    case File.mkdir_p(dir) do
      :ok -> if File.write(mark, Enum.map_join(failed, &"#{&1}\n")) == :ok, do: mark
      {:error, _reason} -> nil
    end
  end

  @alone_reruns 3

  @doc false
  # How many times a failed test reruns alone: `GATEHOUSE_ALONE_RERUNS` when a
  # positive integer, else 3 (`testing/FR-1006`).
  @spec alone_reruns(String.t() | nil) :: pos_integer()
  def alone_reruns(setting \\ Gatehouse.Config.env("GATEHOUSE_ALONE_RERUNS")) do
    case setting && Integer.parse(setting) do
      {count, ""} when count > 0 -> count
      _unset -> @alone_reruns
    end
  end

  @doc false
  @spec alone_commands([String.t()], [String.t()], [Path.t()]) :: [{String.t(), [String.t()]}]
  def alone_commands(args, tests, files) do
    for(test <- tests, command <- retry_commands(args, [test], []), do: {test, command}) ++
      for file <- files, command <- retry_commands(args, [], [file]), do: {file, command}
  end

  # ⚠️ A lane that treats warnings as errors and printed one failed on it, so a retry of
  # the failed tests alone would pass it on their result.
  defp warned?(compiled, text),
    do: "--warnings-as-errors" in compiled and Regex.match?(~r/^\s*warning: /m, text)

  @doc false
  @spec retry_commands([String.t()], [String.t()], [Path.t()]) :: [[String.t()]]
  def retry_commands(args, tests, files) do
    filters = tag_filters(args)
    only = Enum.flat_map(tests, &["--only", "location:" <> &1])
    paths = tests |> Enum.map(&(&1 |> String.split(":") |> hd())) |> Enum.uniq()

    for {selection, paths} <- [{only, paths}, {[], files}],
        paths != [],
        do: ["test" | filters ++ selection ++ paths]
  end

  # ⚠️ The actor, base and keep-going are the caller's, never a suite's: a fixture
  # repository names its own actor, lacks the caller's base ref, and must stop at its
  # first red.
  defp ports(table, env) do
    ports = [
      {"GATEHOUSE_ACTOR", nil},
      {"GATEHOUSE_BASE", nil},
      {"GATEHOUSE_KEEP_GOING", "0"},
      {"PYTHONDONTWRITEBYTECODE", "1"} | SuiteChecks.free_ports(call(table, :ports, [], []))
    ]

    ports ++ Enum.reject(own_partition(env), fn {key, _} -> List.keymember?(ports, key, 0) end)
  end

  # ⚠️ Never the inherited `MIX_TEST_PARTITION`: a gate run inside another run's
  # partitioned lane would hand it down.
  defp own_partition(env) do
    value = with {_, value} <- List.keyfind(env, "MIX_TEST_PARTITION", 0), do: value
    [{"MIX_TEST_PARTITION", value} | Enum.reject(env, &(elem(&1, 0) == "MIX_TEST_PARTITION"))]
  end

  defp lane_tmp(dir, index), do: Path.join(dir, "t#{index}")

  # Links Mix's build-lock directory under `tmp`, a lane's `TMPDIR`, to this process's.
  # ⚠️ Mix keeps that lock under `System.tmp_dir!()`: lanes with their own `TMPDIR` would
  # each take their own and compile one `_build` at once.
  @doc false
  @spec share_build_lock(Path.t()) :: Path.t()
  def share_build_lock(tmp) do
    name = "mix_lock_user#{Mix.Utils.detect_user_id!()}"
    shared = Path.join(System.tmp_dir!(), name)
    link = Path.join(tmp, name)
    File.mkdir_p!(shared)

    case File.read_link(link) do
      {:ok, ^shared} ->
        :ok

      _other ->
        File.rm_rf!(link)
        File.ln_s!(shared, link)
    end

    link
  end

  defp tag_filters(args) do
    args
    |> Enum.chunk_every(2, 1, [nil])
    |> Enum.flat_map(fn
      [flag, value] when flag in ["--only", "--exclude", "--include"] -> [flag, value]
      _other -> []
    end)
  end

  # ⚠️ Past `wait` milliseconds without a slot it withdraws and raises, so a slot that is
  # never freed fails the caller instead of holding it.
  @doc false
  def with_slot(table, fun, kind \\ "lane", wait \\ :infinity, pool \\ nil) do
    slots = lane_slots(table, pool)
    ref = Process.monitor(slots)
    send(slots, {:take, self(), Gatehouse.Budget.cost(kind)})

    receive do
      :slot -> Process.demonitor(ref, [:flush])
      {:DOWN, ^ref, :process, _pid, reason} -> pool_down!(kind, reason)
    after
      wait -> withdraw(slots, kind, wait, ref)
    end

    try do
      fun.()
    after
      send(slots, {:give, self()})
    end
  end

  # ⚠️ The pool answers a withdrawal after every message before it, so a slot it gave
  # meanwhile is already here to hand back.
  defp withdraw(slots, kind, wait, ref) do
    send(slots, {:withdraw, self(), ref})

    receive do
      {^ref, :withdrawn} -> Process.demonitor(ref, [:flush])
      {:DOWN, ^ref, :process, _pid, reason} -> pool_down!(kind, reason)
    end

    receive do
      :slot -> send(slots, {:give, self()})
    after
      0 -> :ok
    end

    Mix.raise("waited #{div(wait, 1000)} s for a #{kind} slot")
  end

  defp pool_down!(kind, reason),
    do: Mix.raise("the lane pool ended while a #{kind} waited for a slot: #{inspect(reason)}")

  @doc "Runs `fun` on each of `items` side by side, each under a slot of `kind`; the results in order."
  def side_by_side(items, kind, fun) do
    items
    |> Task.async_stream(&with_slot(nil, fn -> fun.(&1) end, kind),
      timeout: :infinity,
      max_concurrency: max(length(items), 1),
      ordered: true
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  defp lane_slots(_table, pool) when is_pid(pool), do: pool

  defp lane_slots(table, nil) do
    case Process.whereis(:gatehouse_lane_slots) do
      nil ->
        plan = budget(table)
        Mix.shell().info("budget: " <> plan.reason)
        pid = slot_pool(pool_opts(table, plan))

        try do
          Process.register(pid, :gatehouse_lane_slots)
          pid
        rescue
          ArgumentError ->
            Process.exit(pid, :kill)
            Process.whereis(:gatehouse_lane_slots)
        end

      pid ->
        pid
    end
  end

  # testing/FR-1242: a pinned lane count keeps its fixed ceiling; else the
  # machine cap bounds the pool and live idle cores admit, the plan's
  # reading seeding them. testing/FR-1525: a lane the pool does not size
  # counts the plan's cases.
  @doc false
  def pool_opts(table, plan) do
    load = [load: load_reader(Gatehouse.Config.root())]

    if pinned(table, :at_once, "GATEHOUSE_TEST_LANES") do
      # testing/FR-1525: a pinned lane count fixes the lanes, not the room of connections.
      [units: plan.units, db_cases: plan.db_cases, lane_cases: plan.cases] ++ load
    else
      [
        cap: Gatehouse.HeavyRun.machine_slots(),
        idle: :sample,
        seed: plan.idle,
        headroom: Settings.get().headroom,
        lane_cases: if(sized_cases(table), do: nil, else: plan.cases),
        db_cases: plan.db_cases,
        window: Settings.get().admission_window
      ] ++ load
    end
  end

  # testing/FR-1420: a reader of why the seat's five-minute load holds a
  # further lane, nil under the ceiling or without a reading. The ceiling is
  # read once, from `root`; the reader only reads the load.
  @doc false
  def load_reader(root \\ Gatehouse.Config.root()) do
    ceiling = Gatehouse.HeavyRun.Seat.ceiling(root)
    fn -> Gatehouse.HeavyRun.Seat.over(Gatehouse.HeavyRun.Seat.loads(), ceiling) end
  end

  # The lane pool (`testing/FR-901`, `testing/FR-1242`, design D1). `units:`
  # pins a fixed ceiling, as a pinned lane count does. Unpinned, `cap:` (the
  # machine's slots) bounds it and `idle:` (a reader of idle cores, or
  # `:sample` for this machine's sampler, its mean over `window:` readings,
  # `seed:` standing in until its first reading) admits a lane only while the
  # idle cores, less what each lane in the settle window holds and
  # `headroom:`, leave it at least 2 cores. A lane holds the larger of the
  # cores it used since it started (a `{:cpu, lane, ms}` report, one core
  # before the first; `testing/FR-1305`) and, sized, the cores its cases were
  # computed from (`testing/FR-1492`). Its settle window is the `settle` its
  # take names, else `settle:`. Free memory less `reserve:` and the costs in
  # the settle window must cover a lane's cost either way, and one lane
  # always starts when none runs. A `{:take, lane, cost, :sized}` (or
  # `{:take, lane, cost, :sized, scenarios, settle}`) is answered
  # `{:slot, cases}`, the `--max-cases` of `testing/FR-901` over its share of
  # the cores those leave at that lane's start, an even split among the takes
  # waiting then and at least 2 (nil without a reading), the cases of
  # the held lanes together within `db_cases:`, a plain lane counting
  # `lane_cases:` there, and a lane waits for that room (`testing/FR-1525`); a
  # plain take is answered `:slot`. A seventh element of a take is the item's bound, step and prediction
  # (`take_item/3`), by which the waiting are picked. `load:` (a reader of
  # `load_reader/1`'s shape) holds a further lane, pinned or not, while it names
  # a reason; the first lane starts whatever it says (`testing/FR-1420`, design D3).
  @doc false
  def slot_pool(opts) do
    units = Keyword.get(opts, :units)

    state = %{
      cap: Keyword.get(opts, :cap, units),
      idle: if(units, do: nil, else: Keyword.get(opts, :idle)),
      seed: Keyword.get(opts, :seed),
      headroom: Keyword.get(opts, :headroom, 2),
      db_cases: Keyword.get(opts, :db_cases),
      lane_cases: Keyword.get(opts, :lane_cases),
      free: Keyword.get(opts, :free, &Gatehouse.Budget.available/0),
      reserve: Keyword.get_lazy(opts, :reserve, fn -> Gatehouse.Budget.reserve(%{}) end),
      settle: Keyword.get(opts, :settle, 30_000),
      recheck: Keyword.get(opts, :recheck, 2_000),
      held: %{},
      machine_wait: MapSet.new(),
      waiting: [],
      globals: MapSet.new(),
      recent: [],
      used: %{},
      window: Keyword.get(opts, :window, 5),
      timer: nil,
      clock: Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end),
      idle_queued: 0,
      lane_ms: 0,
      last: nil,
      # testing/FR-1246: the Docker turns the held items' scenarios take, and
      # the most items held at once with the bound that held the queue there.
      turns: Keyword.get(opts, :turns, &Gatehouse.HeavyRun.Turns.count/0),
      peak: 0,
      held_by: nil,
      # testing/FR-1420: the seat's load reader, and why the queue's head waits now.
      load: Keyword.get(opts, :load),
      wait: nil,
      # testing/FR-2076: how long the load may hold a lane, since when it has, and its reason now.
      load_hold: Keyword.get(opts, :load_hold, 300_000),
      load_since: nil,
      over: nil
    }

    spawn(fn ->
      idle =
        if state.idle == :sample,
          do: Gatehouse.Budget.idle_reader(System.schedulers_online(), window: state.window),
          else: state.idle

      pool_loop(%{state | idle: idle, last: state.clock.()})
    end)
  end

  defp pool_loop(state) do
    receive do
      message -> state |> tick() |> handle(message) |> pool_loop()
    end
  end

  # testing/FR-1242: the time a lane waited while at least the headroom and
  # one more core sat idle, so a step can say its queue left cores unused.
  defp tick(state) do
    now = state.clock.()
    cores = idle_cores(state)

    idle_queued =
      if not Enum.any?(state.waiting, &startable?(state, &1)) or cores == nil or
           cores < state.headroom + 1,
         do: state.idle_queued,
         else: state.idle_queued + max(now - state.last, 0)

    # testing/FR-1243: lane-milliseconds held, the step's mean admitted lanes over its wall.
    lane_ms = state.lane_ms + map_size(state.held) * max(now - state.last, 0)
    %{state | idle_queued: idle_queued, lane_ms: lane_ms, last: now}
  end

  defp handle(state, {:take, _, _, :sized, _, _, _} = take), do: take(state, take)
  defp handle(state, {:take, _, _, :sized, _, _} = take), do: take(state, take)
  defp handle(state, {:take, _, _, :sized} = take), do: take(state, take)
  defp handle(state, {:take, _, _} = take), do: take(state, take)

  defp handle(state, {:take, lane}) do
    send(self(), {:take, lane, Gatehouse.Budget.cost("lane")})
    state
  end

  defp handle(state, {:give, lane}) when is_map_key(state.held, lane) do
    Process.demonitor(elem(state.held[lane], 0), [:flush])
    state |> release(lane) |> admit()
  end

  defp handle(state, {:DOWN, _ref, :process, lane, _reason}) when is_map_key(state.held, lane),
    do: state |> release(lane) |> admit()

  # testing/FR-1305: a held lane's CPU milliseconds since it started.
  defp handle(state, {:cpu, lane, ms}) when is_map_key(state.held, lane),
    do: %{state | used: Map.put(state.used, lane, ms)}

  defp handle(state, {:withdraw, lane, ref}) do
    send(lane, {ref, :withdrawn})
    Map.update!(state, :waiting, &Enum.reject(&1, fn item -> item.lane == lane end))
  end

  defp handle(state, {:machine_wait, lane, waiting}) do
    change = if waiting, do: &MapSet.put/2, else: &MapSet.delete/2
    %{state | machine_wait: change.(state.machine_wait, lane)}
  end

  defp handle(state, {:status, from, ref}) do
    send(from, {ref, status(state)})
    state
  end

  defp handle(state, :recheck), do: %{state | timer: nil} |> admit()
  defp handle(state, :reset_peak), do: %{state | peak: map_size(state.held), held_by: nil}
  defp handle(state, _other), do: state

  defp take(state, take), do: state |> enqueue(take) |> queued() |> admit()

  # testing/FR-1492: the takes already sent queue before any is admitted, so
  # each is sized against all of them.
  defp queued(state) do
    receive do
      {:take, _, _, :sized, _, _, _} = take -> state |> enqueue(take) |> queued()
      {:take, _, _, :sized, _, _} = take -> state |> enqueue(take) |> queued()
      {:take, _, _, :sized} = take -> state |> enqueue(take) |> queued()
      {:take, _, _} = take -> state |> enqueue(take) |> queued()
    after
      0 -> state
    end
  end

  defp enqueue(state, take), do: Map.update!(state, :waiting, &(&1 ++ [item(take)]))

  defp item({:take, lane, cost, :sized, scenarios, settle, item}),
    do: Map.merge(item({:take, lane, cost, :sized, scenarios, settle}), item)

  defp item({:take, lane, cost, :sized, scenarios, settle}),
    do: %{
      lane: lane,
      cost: cost,
      sized?: true,
      scenarios: scenarios,
      settle: settle,
      machine_global: nil,
      step: nil,
      plan: nil,
      rank: nil,
      ms: nil
    }

  defp item({:take, lane, cost, :sized}), do: item({:take, lane, cost, :sized, nil, nil})
  defp item({:take, lane, cost}), do: %{item({:take, lane, cost, :sized}) | sized?: false}

  # testing/FR-1508: a machine-global item waits while as many run as its table holds.
  defp startable?(_state, %{machine_global: nil}), do: true
  defp startable?(state, %{machine_global: at_once}), do: MapSet.size(state.globals) < at_once

  # testing/FR-1360: the first item of the step whose turn it is. Each step keeps
  # its own order; across steps the rule of `poles_first/3` picks from their
  # heads, a lane with no prediction after the long poles.
  defp next(state) do
    case state.waiting |> Enum.filter(&startable?(state, &1)) |> Enum.uniq_by(& &1.step) do
      [] ->
        nil

      [only] ->
        only

      heads ->
        plans = for %{plan: %{} = plan} <- heads, do: plan
        share = plans |> Enum.map(& &1.long_pole) |> Enum.min(fn -> 0 end)
        total = Enum.sum_by(plans, & &1.total_ms)
        longest = plans |> Enum.map(& &1.longest_ms) |> Enum.max(fn -> 0 end)
        wall = max(div(total, state.cap || 1), longest)
        if share > 0, do: Enum.min_by(heads, &turn(&1, wall, share)), else: hd(heads)
    end
  end

  defp turn(%{ms: nil}, _wall, _share), do: {2, -1, 0}
  defp turn(%{rank: 0}, _wall, _share), do: {0, 0, 0}

  defp turn(%{ms: ms, rank: rank}, wall, share),
    do: if(pole?(ms, wall, share), do: {1, -ms, 0}, else: {2, rank, -ms})

  defp release(state, lane),
    do: %{
      state
      | held: Map.delete(state.held, lane),
        machine_wait: MapSet.delete(state.machine_wait, lane),
        used: Map.delete(state.used, lane),
        globals: MapSet.delete(state.globals, lane),
        recent: Enum.reject(state.recent, &(elem(&1, 2) == lane))
    }

  defp status(state) do
    %{
      held: Map.keys(state.held) -- MapSet.to_list(state.machine_wait),
      machine_wait: state.machine_wait,
      waiting: Enum.map(state.waiting, & &1.lane),
      idle: idle_cores(state),
      settling: settling(state),
      reading: reading(state),
      idle_queued: state.idle_queued,
      lane_ms: state.lane_ms,
      peak: state.peak,
      held_by: state.held_by,
      wait: state.wait
    }
  end

  defp idle_cores(%{idle: nil}), do: nil
  defp idle_cores(state), do: Gatehouse.Budget.cores(state.idle.()) || state.seed

  defp reading(%{idle: nil}), do: nil
  defp reading(state), do: state.idle.()

  defp admit(state) do
    now = state.clock.()

    state = %{
      state
      | recent: Enum.filter(state.recent, fn {at, _, _, _, settle} -> now - at < settle end)
    }

    case {next(state), state.waiting} do
      {nil, []} ->
        %{state | wait: nil}

      {nil, _waiting} ->
        held_by =
          if map_size(state.held) >= state.peak, do: :machine_global, else: state.held_by

        %{state | held_by: held_by, wait: :machine_global}

      {item, waiting} ->
        %{lane: lane, cost: cost, sized?: sized?, scenarios: scenarios, settle: settle} = item
        over = map_size(state.held) > 0 && state.load && state.load.()
        state = %{state | over: over || nil, load_since: over && (state.load_since || now)}

        case room(state, cost, scenarios) do
          {:ok, cases, grant} ->
            state = past_hold(state, lane, now)
            send(lane, if(sized?, do: {:slot, cases}, else: :slot))
            held = map_size(state.held) + 1

            {peak, held_by} =
              if held > state.peak, do: {held, nil}, else: {state.peak, state.held_by}

            admit(%{
              state
              | waiting: List.delete(waiting, item),
                globals:
                  if(item.machine_global,
                    do: MapSet.put(state.globals, lane),
                    else: state.globals
                  ),
                held:
                  Map.put(
                    state.held,
                    lane,
                    {Process.monitor(lane), state.lane_cases || cases, scenarios}
                  ),
                recent: [
                  {now, cost - outside(scenarios), lane,
                   if(sized? and is_nil(state.lane_cases), do: grant, else: 0),
                   settle || state.settle}
                  | state.recent
                ],
                peak: peak,
                held_by: held_by,
                wait: nil
            })

          {:wait, reason} ->
            held_by = if map_size(state.held) >= state.peak, do: reason, else: state.held_by
            recheck(%{state | held_by: held_by, wait: reason})
        end
    end
  end

  defp past_hold(%{over: nil} = state, _lane, _now), do: state

  # ⚠️ The steps share the pool, and the output of the step that started it ends with that step:
  # the line goes to the admitted lane's, from a process whose end leaves the pool running.
  defp past_hold(state, lane, now) do
    text = "lanes: #{state.over} held a lane #{div(now - state.load_since, 1000)} s; starting it"

    with {:group_leader, output} <- Process.info(lane, :group_leader) do
      spawn(fn ->
        Process.group_leader(self(), output)
        Mix.shell().info(text)
      end)
    end

    %{state | load_since: nil}
  end

  defp recheck(%{timer: nil} = state),
    do: %{state | timer: Process.send_after(self(), :recheck, state.recheck)}

  defp recheck(state), do: state

  defp room(state, cost, scenarios) do
    cores = idle_cores(state)
    room = cores && max(trunc(cores - settling(state) - state.headroom), 0)

    grant =
      room && min(max(div(room, Enum.count(state.waiting, &startable?(state, &1))), 2), room)

    cases = grant && min(Gatehouse.Budget.lane_cases(grant), db_room(state))

    cond do
      map_size(state.held) == 0 ->
        {:ok, cases && max(cases, 1), grant || 0}

      state.over && state.clock.() - state.load_since < state.load_hold ->
        {:wait, {:load_ceiling, state.over}}

      state.cap && map_size(state.held) >= state.cap ->
        {:wait, :cap}

      not turns?(state, scenarios) ->
        {:wait, :turns}

      not memory?(state, cost) ->
        {:wait, :memory}

      db_short?(state) ->
        {:wait, :db}

      cores == nil ->
        {:ok, nil, 0}

      grant >= 2 and cases >= 2 ->
        {:ok, cases, grant}

      true ->
        {:wait, :cores}
    end
  end

  # testing/FR-1305, testing/FR-1492: each lane in its settle window counts the
  # larger of the cores it used since it started (one until it reports) and
  # the cores its cases were computed from.
  defp settling(state) do
    now = state.clock.()

    Enum.sum_by(state.recent, fn {at, _cost, lane, grant, _settle} ->
      used =
        case state.used do
          %{^lane => ms} when now > at -> ms / (now - at)
          _ -> 1
        end

      max(used, grant)
    end)
  end

  defp db_room(%{db_cases: nil}), do: :infinity

  defp db_room(state) do
    state.db_cases -
      Enum.sum(
        for {_lane, {_ref, cases, _scenarios}} <- state.held, do: cases || state.lane_cases || 0
      )
  end

  # testing/FR-1525: a further lane waits while the connections left hold
  # fewer cases than it runs: its own pinned cases, else the two a sized lane needs.
  defp db_short?(%{db_cases: nil}), do: false
  defp db_short?(state), do: db_room(state) < (state.lane_cases || 2)

  # testing/FR-1246: a held item's containers run outside the run's group, so
  # their declared memory counts against its room for as long as it runs;
  # a lane's own share only in the settle window, until the reading sees it.
  defp memory?(state, cost) do
    case state.free.() do
      nil ->
        true

      free ->
        containers = Enum.sum(for {_lane, {_ref, _cases, s}} <- state.held, do: outside(s))
        settling = Enum.sum(Enum.map(state.recent, &elem(&1, 1)))
        free - state.reserve - settling - containers >= cost
    end
  end

  # The Docker turns of `testing/FR-1094` bound the scenarios inside at once.
  defp turns?(_state, nil), do: true
  defp turns?(_state, %{turns: 0}), do: true

  defp turns?(state, %{turns: turns}) do
    held = Enum.sum(for {_lane, {_ref, _cases, %{turns: t}}} <- state.held, do: t)
    held + turns <= state.turns.()
  end

  defp outside(nil), do: 0
  defp outside(%{outside: bytes}), do: bytes

  # The slot a lane asks for, `{cost, scenarios}`: a tier item's lane `env`
  # names its Molecule scenarios (`GATEHOUSE_TIER_SCENARIOS`, `testing/FR-1246`),
  # and it costs `lane_cost` plus `scenario_bytes` a scenario, those outside
  # the run's group, and takes a Docker turn a scenario; any other lane costs
  # `lane_cost` and `scenarios` is nil. Public for its test.
  @doc false
  def scenario_cost(env, lane_cost, scenario_bytes) do
    case List.keyfind(env, "GATEHOUSE_TIER_SCENARIOS", 0) do
      {_, names} ->
        turns = names |> String.split() |> length()
        outside = turns * scenario_bytes
        {lane_cost + outside, %{turns: turns, outside: outside}}

      nil ->
        {lane_cost, nil}
    end
  end

  # The most items the pool held at once and the bound that held the queue
  # there (`testing/FR-1246`), from its status; nil before any item. Public
  # for its test.
  @doc false
  def most_at_once(%{peak: peak, held_by: by}) when peak > 0,
    do: "  most items at once #{peak}, " <> held_by(by)

  def most_at_once(_status), do: nil

  defp held_by(nil), do: "the queue never waited there"
  defp held_by(:machine_global), do: "held there by the machine-global items at once"
  defp held_by(:turns), do: "held there by the Docker turns"
  defp held_by(:memory), do: "held there by memory"
  defp held_by(:cores), do: "held there by idle cores"
  defp held_by(:cap), do: "held there by the lane cap"
  defp held_by(:db), do: "held there by DB connections"
  defp held_by({:load_ceiling, reason}), do: "held there by the load ceiling (#{reason})"

  @doc false
  def budget(table) do
    key = {__MODULE__, :budget, table}

    with nil <- :persistent_term.get(key, nil) do
      inputs =
        Gatehouse.Budget.inputs(
          db_connections: pinned(table, :db_connections, "GATEHOUSE_DB_CONNECTIONS")
        )

      plan =
        Gatehouse.Budget.plan(inputs,
          cost: Gatehouse.Budget.cost("lane"),
          units: pinned(table, :at_once, "GATEHOUSE_TEST_LANES"),
          total: pinned(table, :cases, "GATEHOUSE_TEST_CASES")
        )

      Gatehouse.Budget.export_child_env(plan.units)
      :persistent_term.put(key, plan)
      plan
    end
  end

  # testing/FR-1525: the connections the run may hold at once on the
  # database cluster it shares; the table's own figure, else
  # `GATEHOUSE_DB_CONNECTIONS` when a positive integer, else nil (no bound).
  @doc false
  def db_connections(table), do: pinned(table, :db_connections, "GATEHOUSE_DB_CONNECTIONS")

  defp pinned(table, callback, env) do
    from_table = table && function_exported?(table, callback, 0) && apply(table, callback, [])

    cond do
      is_integer(from_table) -> from_table
      env -> env_count(env)
      true -> nil
    end
  end

  @doc "How many lanes run at once: the budget's units."
  def at_once(table), do: budget(table).units

  @doc """
  How many partitions the affected queue's serial lane may split into: the
  table's count, else `GATEHOUSE_TEST_PARTITIONS`, else the lanes at once. A
  full run takes `full_run_partitions/2` instead.
  """
  def partitions(table),
    do: pinned(table, :partitions, "GATEHOUSE_TEST_PARTITIONS") || at_once(table)

  @doc """
  How many partitions a full run splits a `:partitioned` lane into
  (`testing/FR-1418`): the table's count, else `GATEHOUSE_TEST_PARTITIONS`,
  else `tests: [partitions:]` of the project at `root`; `:auto` is the
  seat's CPUs over the host's heavy seats, held between 2 and 8. Never the
  lanes at once of the start reading: ExUnit splits files by the count, so
  it is fixed when the lanes are built, and the pool admits them as cores
  free.
  """
  @spec full_run_partitions(module(), Path.t()) :: pos_integer()
  def full_run_partitions(table, root \\ Gatehouse.Config.root()) do
    case pinned(table, :partitions, "GATEHOUSE_TEST_PARTITIONS") ||
           Settings.get(root).partitions do
      :auto -> auto_partitions()
      count -> count
    end
  end

  @auto_partitions 2..8

  defp auto_partitions do
    seats =
      case length(Gatehouse.HeavyRun.Records.host_seats()) do
        0 -> Gatehouse.HeavyRun.count()
        seats -> seats
      end

    (Gatehouse.HeavyRun.Seat.cpus() / max(seats, 1))
    |> trunc()
    |> max(@auto_partitions.first)
    |> min(@auto_partitions.last)
  end

  @doc "The `--max-cases` of one lane: the budget's cases a lane."
  def max_cases(table), do: budget(table).cases

  defp env_count(name) do
    case Integer.parse(Gatehouse.Config.env(name) || "") do
      {count, ""} when count > 0 -> count
      _unset -> nil
    end
  end

  defp compiled(nil, _dir), do: []
  defp compiled(table, dir), do: call(table, :compiled, [dir], [])

  defp compile_shared_build(root) do
    case System.cmd("mix", ["compile"],
           cd: root,
           env: [{"MIX_ENV", "test"}],
           stderr_to_stdout: true
         ) do
      {_out, 0} -> :ok
      {out, _status} -> Mix.raise("compile before the lanes failed\n" <> out)
    end
  end

  @build_vars ~w(MIX_ENV MIX_TARGET MIX_BUILD_PATH MIX_BUILD_ROOT MIX_DEPS_PATH)

  # testing/FR-1229: one `mix compile` in the test env per lane directory and build before
  # any lane starts, so a lane run with `--no-deps-check` never writes the consolidated
  # protocols its neighbours read. A directory that fails starts no lane at all.
  # testing/FR-1330: directories with their own build path compile side by side, up to
  # `jobs`; those that share one build path compile in turn.
  @doc false
  def compile_lane_dirs(lanes, root, table, jobs \\ compile_jobs()) do
    failures =
      lanes
      |> dir_groups(root)
      |> Task.async_stream(
        fn group ->
          Enum.flat_map(group, fn {{_name, dir, _args, env}, index} ->
            for failure <- compile_lane_dir(dir, root, table, env), do: {index, failure}
          end)
        end,
        max_concurrency: jobs,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.flat_map(fn {:ok, found} -> found end)
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(&elem(&1, 1))

    if failures != [] do
      Mix.raise(
        "compile before the lanes failed, so no lane started:\n" <>
          Enum.map_join(failures, "\n", fn {app_dir, out} -> "#{shown_dir(app_dir)}:\n#{out}" end)
      )
    end

    :ok
  end

  defp dir_groups(lanes, root) do
    lanes
    |> Enum.filter(fn {_name, _dir, args, _env} -> is_list(args) end)
    |> Enum.uniq_by(fn {_name, dir, _args, env} -> dir_key(dir, root, env) end)
    |> Enum.with_index()
    |> Enum.group_by(fn {{_name, dir, _args, env}, _index} -> build_path(dir, root, env) end)
    |> Map.values()
  end

  defp dir_key(dir, root, env), do: {Path.expand(dir, root), build_env(env)}

  # testing/FR-1124: with a build registry open each directory compiles once the builds it
  # reads are ready (`DirCompiles`); else every directory compiles first.
  defp compile_dirs(lanes, root, table, stop) do
    if BuildRegistry.open?() do
      lanes
      |> dir_groups(root)
      |> Enum.map(fn group ->
        for {{_name, dir, _args, env}, _index} <- group,
            do:
              {dir_key(dir, root, env), fn -> builds_ready(dir, root) end,
               fn -> compile_lane_dir(dir, root, table, env) end}
      end)
      |> DirCompiles.start(compile_jobs(), stop)
    else
      compile_lane_dirs(lanes, root, table)
      nil
    end
  end

  defp builds_ready(dir, root) do
    case BuildRegistry.await(Path.expand(dir, root)) do
      :ok ->
        :ok

      {:failed, builds} ->
        [
          {dir,
           "a build it reads failed: " <>
             Enum.map_join(builds, ", ", &"#{elem(&1, 1)} (#{elem(&1, 0)})")}
        ]
    end
  end

  defp dir_compiled({nil, _key}, _take, _stop, _stop_run), do: :ok

  defp dir_compiled({board, key}, take, stop, stop_run) do
    case if(key, do: DirCompiles.result(board, key), else: []) do
      [] ->
        take_now(take, stop)

      :stopped ->
        :stopped

      _failures ->
        stop_run.()
        :stopped
    end
  end

  defp take_now(false, _stop), do: :ok

  defp take_now({slots, take}, stop) do
    if :atomics.get(stop, 1) != 0 do
      :stopped
    else
      send(slots, take_message(self(), take))
      # A stop between the check and the take: the pool handles them in order.
      if :atomics.get(stop, 1) != 0, do: send(slots, {:withdraw, self(), :lane_stop})
      :ok
    end
  end

  defp raise_dir_failures(board) do
    results = DirCompiles.results(board)
    DirCompiles.close(board)
    failures = results |> Map.values() |> Enum.filter(&is_list/1) |> Enum.concat() |> Enum.sort()

    if failures != [] do
      Mix.raise(
        "compile before the lanes failed, so no lane of these directories started:\n" <>
          Enum.map_join(failures, "\n", fn {app_dir, out} -> "#{shown_dir(app_dir)}:\n#{out}" end)
      )
    end
  end

  defp compile_lane_dir(app_dir, root, table, env) do
    strict = Enum.filter(compiled(table, app_dir), &(&1 == "--warnings-as-errors"))

    env =
      env
      |> Enum.reject(fn {key, _} -> key in ["MIX_TEST_PARTITION", "GATEHOUSE_ACTOR"] end)
      |> Enum.concat([{"MIX_ENV", "test"}, {"GATEHOUSE_ACTOR", nil}, {"MIX_TEST_PARTITION", nil}])
      |> Enum.uniq_by(&elem(&1, 0))

    # `testing/FR-1547/D3`: a directory whose stale dependents were marked compiles whole once.
    marked = DepBuilds.mark_stale(Path.expand(app_dir, root), env)
    force = if Enum.any?(marked, fn {_lib, apps} -> apps != [] end), do: ["--force"], else: []

    case Gatehouse.CodeLinks.compile(["mix", "compile" | force ++ strict],
           root: root,
           cd: Path.expand(app_dir, root),
           env: env
         ) do
      {_out, 0} ->
        []

      {out, _status} ->
        [{app_dir, out |> String.split("\n") |> Enum.take(-40) |> Enum.join("\n")}]
    end
  end

  defp build_env(env),
    do: env |> Enum.filter(fn {key, _} -> key in @build_vars end) |> Enum.sort()

  # ⚠️ Lanes whose directories share this build path must not compile at once.
  defp build_path(dir, root, env) do
    from = Path.expand(dir, root)

    case List.keyfind(env, "MIX_BUILD_PATH", 0) do
      {_, path} when is_binary(path) ->
        Path.expand(path, from)

      _ ->
        # ⚠️ `{"MIX_BUILD_ROOT", nil}` unsets it for the child: the default.
        base =
          case List.keyfind(env, "MIX_BUILD_ROOT", 0) do
            {_, base} when is_binary(base) -> base
            _ -> "_build"
          end

        Path.expand(Path.join(base, "test"), from)
    end
  end

  # testing/FR-1330: `GATEHOUSE_COMPILE_JOBS` compiles at once, 4 when unset.
  defp compile_jobs do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_COMPILE_JOBS") || "") do
      {jobs, ""} when jobs > 0 -> jobs
      _ -> 4
    end
  end

  defp shown_dir(""), do: "the root"
  defp shown_dir(app_dir), do: app_dir

  @doc """
  The step's queue (`testing/FR-1243`): the selected files
  of each base lane's directory, one set per rank (`Gatehouse.Tests.Risk`),
  each cut by recorded duration into the fewest items predicted at most the
  step's share, the predicted total over the pinned lanes at once, else the
  machine's slots, or one file an item; a file predicted above the share is
  an item of its own, no item names no file, and items below the
  `item_floor:` setting merge (`testing/FR-1304`). The queue runs by rank and then
  longest first, its long poles before every item but those of rank 0
  (`testing/FR-1360`). A plain item's `MIX_TEST_PARTITION` is
  `Gatehouse.Tests.Risk.pooled/0`, handed out when it starts; with no serial
  lane, a directory's machine-global files of a rank are one item of their
  own with no partition. A lane with no file is dropped; the serial lane
  takes only the machine-global files, by name, in at most the table's
  `machine_global_partitions/0`, or #{@machine_global} (`testing/FR-1508`). Every lane gets the budget's `--max-cases`. It prints the
  step's predicted wall time and keeps it for the step's bound.
  """
  def affected_lanes(table, root, selection), do: affected_lanes(table, root, selection, [])

  @doc false
  def affected_lanes(table, root, selection, opts) do
    partitions = partitions(table)
    all = table.base_lanes()
    lanes = Keyword.get(opts, :lanes, all)
    dirs = all |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
    store = Store.default(root)

    serial =
      Enum.find_value(all, fn {name, _, _, _} -> table.split(name) == :serial && name end)

    durations = %{
      machine_global: Store.durations(store, :machine_global),
      plain: Store.durations(store, :plain)
    }

    # testing/FR-1303: each file's slowest recorded time bounds its prediction.
    slowest =
      Map.new([:machine_global, :plain], fn tier ->
        {tier,
         Map.new(Store.samples(store, tier), fn {test, kept} ->
           {test, Enum.max(List.wrap(kept))}
         end)}
      end)

    # testing/FR-1244: the per-test times a file with no row counts, and
    # each directory's measured ratio.
    tests = Store.durations(store, :tests)
    measured = Prediction.rows(store)
    settings = Settings.get(root)
    floor_ms = settings.item_floor[:seconds] * 1000
    factor = Keyword.get(settings.targets || [], :prediction_factor, 2)

    case Enum.reject(selection.tests, fn test ->
           Enum.any?(dirs, &Affected.in_dir?(test, &1))
         end) do
      [] -> :ok
      orphans -> Mix.raise("no lane runs these selected files:\n  " <> Enum.join(orphans, "\n  "))
    end

    held_tests = call(table, :held, [root, selection.tests], %{})
    files = Map.new(Affected.lane_files(lanes, selection, held_tests, serial))
    # testing/FR-1380: a lane filtered by `--only TAG` takes the files that can hold a TAG test.
    files = OnlyTags.lane_files(files, lanes, fn -> Affected.graph(root, store) end)
    held = Enum.flat_map(call(table, :held_tags, [], []), &["--exclude", "#{&1}"])

    max_cases = max_cases(table)

    groups =
      Enum.flat_map(lanes, fn {name, app_dir, args, env} ->
        files = files[name]

        {count, args, tier} =
          case table.split(name) do
            :serial ->
              {machine_global_partitions(table, partitions), held, :machine_global}

            _plain ->
              {nil, args ++ held, :plain}
          end

        machine_global = Map.get(selection, :machine_global, MapSet.new())
        tiers = tiers_of(tier, files, app_dir, machine_global)
        relative = tier_rows(durations, tiers, app_dir)

        app_root = Path.expand(app_dir, root)
        missing = Enum.reject(files, &is_map_key(relative, &1))
        ratio = Prediction.ratio(Map.get(measured, app_dir, []), floor_ms)

        own_slowest =
          for {test, ms} <- slowest[tier],
              Affected.in_dir?(test, app_dir),
              into: tier_rows(slowest, tiers, app_dir),
              do: {Path.relative_to(test, app_dir), ms}

        dir_slowest = own_slowest |> Map.values() |> Enum.max(fn -> nil end)

        own = Map.take(own_times(tests, app_dir), missing)

        base =
          relative
          |> Prediction.fill(
            files,
            app_root,
            Prediction.per_test(tests, app_dir, settings.fallback_test_ms),
            own
          )
          |> Affected.async_weighted(files, app_root, max_cases)

        weighted =
          Map.new(base, fn {file, ms} ->
            cap =
              if Map.has_key?(own, file), do: nil, else: Map.get(own_slowest, file, dir_slowest)

            {file, ms |> Prediction.scale(ratio) |> Prediction.bound(cap, factor)}
          end)

        ranked = Risk.groups(files, &Path.join(app_dir, &1), Map.get(selection, :ranks, %{}))
        partitioned? = count != nil and min(count, length(files)) > 1

        for {rank, files} <- ranked,
            name = if(match?([_], ranked), do: name, else: Risk.named(name, rank)),
            {name, kind, files} <- kinds(name, count, files, app_dir, serial, selection),
            do: %{
              lane: {name, app_dir, with_max_cases(args, max_cases), env},
              rank: rank,
              kind: kind,
              at_once: count,
              files: files,
              weighted: weighted,
              base: base,
              missing: missing,
              partitioned?: partitioned?
            }
      end)

    total = groups |> Enum.map(&predicted(&1.files, &1.weighted)) |> Enum.sum()

    {cap, bound} =
      case Keyword.fetch(opts, :cap) do
        {:ok, cap} -> {cap, "given"}
        :error -> queue_cap(table)
      end

    share = max(div(total, max(cap, 1)), 1)
    recorded = Store.durations(store, :lane)
    floor = {settings.item_floor[:files], floor_ms}
    items = Enum.flat_map(groups, &items(&1, share, floor))
    merge_floor = &StartOverhead.floor_ms(store, &1, settings)

    unmerged =
      Enum.count(items, fn {_rank, ms, {_name, dir, _args, _env}, _check} = item ->
        ItemMerge.unrecorded?(item) and ms < merge_floor.(dir)
      end)

    items = ItemMerge.merge(items, merge_floor)

    # testing/FR-1563: an item's planned cost is its prediction plus its directory's start overhead.
    overheads = StartOverhead.overheads(store)

    items =
      Enum.map(items, fn {rank, ms, {_name, dir, _args, _env} = lane, check} ->
        planned = ms + Map.get(overheads, dir, 0)
        {rank, planned, lane, Map.put(check, :planned_ms, planned)}
      end)

    planned = items |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    longest = items |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 0 end)
    wall = max(div(planned, max(cap, 1)), longest)
    load = Store.load_factor()

    # testing/FR-1243: the step's planned wall time, kept for its bound;
    # testing/FR-1244: each item's prediction, checked when it ends.
    Process.put(:gatehouse_queue_plan, %{
      step: make_ref(),
      load_factor: load,
      long_pole: settings.long_pole,
      total_ms: planned,
      longest_ms: longest,
      wall_ms: wall,
      cap: max(cap, 1),
      files: file_times(groups),
      lanes: Map.new(items, fn {_rank, _ms, {name, _, _, _}, check} -> {name, check} end)
    })

    ranked =
      Enum.sort_by(items, fn {rank, _ms, lane, _check} = item ->
        {rank, -length_ms(item, recorded), elem(lane, 0)}
      end)

    queue =
      ranked |> poles_first(wall, settings.long_pole) |> longest_global_first(recorded)

    if items != [] do
      moved = moved_ahead(queue, longest_global_first(ranked, recorded), wall, settings.long_pole)

      Mix.shell().info(
        "  #{length(items)} items, #{div(total, 1000)} s predicted, " <>
          overhead_text(planned - total) <>
          "about #{div(round(wall * load), 1000)} s of wall time on #{cap} lanes (#{bound})" <>
          factor_text(load) <> poles_text(moved)
      )

      if unmerged > 0, do: Mix.shell().info("  #{unmerged} unrecorded items left unmerged")
    end

    Enum.map(queue, &elem(&1, 2))
  end

  # The long poles of `queue` that start earlier than in `before`.
  defp moved_ahead(queue, before, wall, share) do
    place = Map.new(Enum.with_index(before), fn {item, index} -> {lane_name(item), index} end)

    for {{rank, ms, _lane, _check} = item, index} <- Enum.with_index(queue),
        rank != 0 and pole?(ms, wall, share),
        index < place[lane_name(item)],
        do: {lane_name(item), ms}
  end

  defp lane_name({_rank, _ms, lane, _check}), do: elem(lane, 0)

  defp poles_text([]), do: ""

  defp poles_text(poles) do
    "; long poles: " <>
      Enum.map_join(poles, ", ", fn {name, ms} -> "#{name} #{div(ms, 1000)} s" end)
  end

  # testing/FR-1360: after the items of rank 0, the long poles, longest first.
  defp poles_first(items, wall, share) do
    Enum.sort_by(items, fn {rank, ms, _lane, _check} ->
      cond do
        rank == 0 -> {0, 0}
        pole?(ms, wall, share) -> {1, -ms}
        true -> {2, 0}
      end
    end)
  end

  defp pole?(ms, wall, share), do: share > 0 and ms > 0 and ms >= share * wall

  defp length_ms({_rank, predicted, {_name, app_dir, args, _env}, _check}, recorded),
    do: Map.get(recorded, Affected.lane_key(app_dir, args), predicted)

  # testing/FR-1508: the serial lane's items hold their places in the queue, longest first.
  defp longest_global_first(items, recorded) do
    global? = fn {_rank, _ms, _lane, check} -> match?({:fixed, _}, check.kind) end
    longest = items |> Enum.filter(global?) |> Enum.sort_by(&(-length_ms(&1, recorded)))

    {items, []} =
      Enum.map_reduce(items, longest, fn item, longest ->
        if global?.(item), do: {hd(longest), tl(longest)}, else: {item, longest}
      end)

    items
  end

  # testing/FR-1511: the tier each file's row is read from: the serial lane's files, and
  # the files a table with no serial lane runs apart, read the machine-global tier.
  defp tiers_of(:machine_global, files, _app_dir, _machine_global),
    do: Map.new(files, &{&1, :machine_global})

  defp tiers_of(_plain, files, app_dir, machine_global) do
    Map.new(files, fn file ->
      global? = MapSet.member?(machine_global, Settings.in_app(app_dir, file))
      {file, if(global?, do: :machine_global, else: :plain)}
    end)
  end

  # `rows` (`%{tier => %{test => value}}`) as `%{file => value}` of the lane directory, each file
  # from its tier in `tiers`.
  defp tier_rows(rows, tiers, app_dir) do
    for {tier, table} <- rows,
        {test, value} <- table,
        Affected.in_dir?(test, app_dir),
        file = Path.relative_to(test, app_dir),
        tiers[file] == tier,
        into: %{},
        do: {file, value}
  end

  # testing/FR-1511: each file's own recorded test times summed, by its path in the directory.
  defp own_times(tests, app_dir) do
    for {test, times} <- tests,
        is_map(times),
        times != %{},
        Affected.in_dir?(test, app_dir),
        into: %{},
        do: {Path.relative_to(test, app_dir), times |> Map.values() |> Enum.sum() |> max(1)}
  end

  # The lanes at once a step's share divides by and the bound that set
  # them: the pinned count, else the machine's slots (`testing/FR-901`).
  defp queue_cap(table) do
    case pinned(table, :at_once, "GATEHOUSE_TEST_LANES") do
      nil -> Gatehouse.HeavyRun.machine_cap()
      count -> {count, "pinned"}
    end
  end

  defp kinds(name, count, files, _app_dir, _serial, _selection) when is_integer(count),
    do: [{name, {:fixed, min(count, length(files))}, files}]

  defp kinds(name, nil, files, _app_dir, serial, _selection) when serial != nil,
    do: [{name, :pooled, files}]

  defp kinds(name, nil, files, app_dir, nil, selection) do
    machine_global = Map.get(selection, :machine_global, MapSet.new())

    {alone, pooled} =
      Enum.split_with(files, &MapSet.member?(machine_global, Settings.in_app(app_dir, &1)))

    for {name, kind, files} <- [
          {name, :pooled, pooled},
          {"#{name}-machine-global", :alone, alone}
        ],
        files != [],
        do: {name, kind, files}
  end

  defp file_times(groups) do
    for %{lane: {_name, app_dir, _args, _env}} = group <- groups,
        file <- group.files,
        reduce: %{} do
      times ->
        ms = Map.get(group.weighted, file, 0)
        Map.update(times, Settings.in_app(app_dir, file), ms, &(&1 + ms))
    end
  end

  defp predicted([], _weighted), do: 0
  defp predicted(files, weighted), do: files |> Affected.balanced(weighted, 1) |> hd() |> elem(0)

  # testing/FR-1243: a group's items, `{rank, predicted, lane}`. A pooled
  # group is cut into the fewest items predicted at most `share`, or one
  # file an item; its items take their partition when they start. A
  # serial lane's items run at most its table's count at once
  # (`testing/FR-1508`), under a partition of that count handed out at their start.
  defp items(%{lane: {name, app_dir, args, env}} = group, share, floor) do
    bins =
      case group.kind do
        {:fixed, count} -> Affected.balanced(group.files, group.weighted, count)
        :pooled -> cut(group.files, group.weighted, share, floor)
        :alone -> Affected.balanced(group.files, group.weighted, 1)
      end

    count = length(bins)

    # testing/FR-1304: a fixed partition left empty runs nothing, not its whole suite.
    for {{predicted, files}, index} <- Enum.with_index(bins, 1), files != [] do
      lane = if count == 1, do: name, else: "#{name}-#{index}of#{count}"
      Mix.shell().info("  #{lane}: #{length(files)} files, predicted #{div(predicted, 1000)} s")

      lane_env =
        case group.kind do
          :pooled ->
            [{"MIX_TEST_PARTITION", Risk.pooled()} | env]

          {:fixed, _} when group.partitioned? ->
            [{"MIX_TEST_PARTITION", "#{index}"}, Risk.machine_global_env(group.at_once) | env]

          {:fixed, _} ->
            [Risk.machine_global_env(group.at_once) | env]

          :alone ->
            env
        end

      check = %{
        dir: app_dir,
        base_ms: files |> Enum.map(&Map.get(group.base, &1, 0)) |> Enum.sum(),
        predicted_ms: predicted,
        rank: group.rank,
        missing: Enum.filter(files, &(&1 in group.missing)),
        # testing/FR-1331: what the merge of small items reads.
        kind: if(match?({:fixed, _}, group.kind), do: {:fixed, index}, else: group.kind),
        files: files,
        ranks: Map.new(files, &{&1, group.rank})
      }

      {group.rank, predicted, {lane, app_dir, args ++ files, lane_env}, check}
    end
  end

  @doc false
  # testing/FR-1304: a directory and rank's items, `[{ms, files}]`. A file predicted above
  # `share` is an item of its own; the rest go into the fewest bins of at most `share`, or
  # one file a bin, and an empty bin is dropped. Longest first, a bin below the floor (fewer
  # than `floor_files` files and under `floor_ms`) takes in the next; the last may stay below.
  def cut(files, weighted, share, {floor_files, floor_ms}) do
    {long, rest} = Enum.split_with(files, &(Map.get(weighted, &1, 0) > share))
    alone = for file <- long, do: {Map.get(weighted, file, 0), [file]}

    (alone ++ cut_rest(rest, weighted, share))
    |> Enum.reject(fn {_ms, files} -> files == [] end)
    |> Enum.sort_by(fn {ms, files} -> {-ms, -length(files), files} end)
    |> merge_below(floor_files, floor_ms)
  end

  defp cut_rest([], _weighted, _share), do: []

  defp cut_rest(files, weighted, share) do
    from = max(div(predicted(files, weighted) + share - 1, share), 1)

    Enum.find_value(from..length(files)//1, Affected.balanced(files, weighted, length(files)), fn
      count ->
        bins = Affected.balanced(files, weighted, count)
        if Enum.all?(bins, fn {ms, _files} -> ms <= share end), do: bins
    end)
  end

  defp merge_below([], _floor_files, _floor_ms), do: []

  defp merge_below([first | rest], floor_files, floor_ms) do
    below? = fn {ms, files} -> length(files) < floor_files and ms < floor_ms end

    {last, done} =
      Enum.reduce(rest, {first, []}, fn {ms, files} = bin, {{at_ms, at_files} = at, done} ->
        if below?.(at),
          do: {{at_ms + ms, Enum.sort(at_files ++ files)}, done},
          else: {bin, [at | done]}
      end)

    Enum.reverse([last | done])
  end

  @doc """
  Every base lane, a partitioned one split into the full run's partitions
  (`full_run_partitions/2` of the project at `root`) and the serial one half
  again as far, the serial lanes first. `args` other than none replace every
  lane's args, one lane per directory. `base` stands in for the table's base lanes.
  """
  def side_by_side_lanes(table, args, root \\ Gatehouse.Config.root(), base \\ nil) do
    lanes = base || table.base_lanes()
    partitions = if args == [], do: full_run_partitions(table, root)

    if args == [] do
      lanes
      |> Enum.flat_map(fn {name, _app_dir, _args, _env} = lane ->
        case table.split(name) do
          :serial -> partitioned(lane, serial_partitions(partitions), max_cases(table))
          :partitioned -> partitioned(lane, partitions, partition_cases(table, partitions))
          :single -> [single(lane, max_cases(table))]
        end
      end)
      |> Enum.sort_by(fn {name, _app_dir, _args, _env} -> not serial?(table, lanes, name) end)
    else
      lanes
      |> Enum.map(fn {name, app_dir, _args, env} -> {name, app_dir, args, env} end)
      |> Enum.uniq_by(fn {_name, app_dir, _args, _env} -> app_dir end)
    end
  end

  defp serial?(table, lanes, name) do
    Enum.any?(lanes, fn {base, _, _, _} ->
      table.split(base) == :serial and String.starts_with?(name, base)
    end)
  end

  defp partitioned(lane, 1, max_cases), do: [single(lane, max_cases)]

  defp partitioned({name, app_dir, args, env}, count, max_cases) do
    for index <- 1..count do
      {"#{name}-#{index}of#{count}", app_dir,
       with_max_cases(args ++ ["--partitions", "#{count}"], max_cases),
       [{"MIX_TEST_PARTITION", "#{index}"} | env]}
    end
  end

  defp single({name, app_dir, args, env}, max_cases),
    do: {name, app_dir, with_max_cases(args, max_cases), env}

  # `command` with the `--max-cases` the plan gave it, `planned`, replaced by
  # `cases`, the cases sized at the lane's start (`testing/FR-1242`); a
  # lane's own value, nil cases or nil planned leave it. Public for its test.
  @doc false
  def resize(command, cases, planned) when is_integer(cases) and is_integer(planned) do
    case Enum.split_while(command, &(&1 != "--max-cases")) do
      {head, ["--max-cases", value | tail]} ->
        if value == Integer.to_string(planned),
          do: head ++ ["--max-cases", Integer.to_string(cases) | tail],
          else: command

      _ ->
        command
    end
  end

  def resize(command, _cases, _planned), do: command

  defp sized_cases(table) do
    if pinned(table, :cases, "GATEHOUSE_TEST_CASES"), do: nil, else: max_cases(table)
  end

  # testing/FR-1419: a pinned case total spread over a split lane's partitions,
  # at least one each; else the budget's cases a lane.
  defp partition_cases(table, count) when count > 1 do
    case pinned(table, :cases, "GATEHOUSE_TEST_CASES") do
      nil -> max_cases(table)
      total -> max(div(total, count), 1)
    end
  end

  defp partition_cases(table, _count), do: max_cases(table)

  # `env` with `GATEHOUSE_LANE_CASES`, the `--max-cases` of `command`
  # (`testing/FR-1419`); a command without one leaves it.
  defp with_lane_cases(env, command) do
    case Enum.drop_while(command, &(&1 != "--max-cases")) do
      ["--max-cases", cases | _] ->
        List.keystore(env, "GATEHOUSE_LANE_CASES", 0, {"GATEHOUSE_LANE_CASES", cases})

      _none ->
        env
    end
  end

  defp with_max_cases({:script, _} = script, _cases), do: script

  defp with_max_cases(args, cases) do
    if "--max-cases" in args, do: args, else: args ++ ["--max-cases", "#{cases}"]
  end

  defp machine_global_partitions(table, partitions) do
    default = min(serial_partitions(partitions), @machine_global)
    call(table, :machine_global_partitions, [], default)
  end

  defp serial_partitions(1), do: 1
  defp serial_partitions(partitions), do: div(partitions * 3, 2)

  defp await_side_by_side([], _slots, _started, done), do: done

  defp await_side_by_side(pending, slots, started, done) do
    results =
      pending
      |> Enum.map(fn {_app, task} -> task end)
      |> Task.yield_many(60_000)
      |> Map.new()

    {finished, running} = Enum.split_with(pending, fn {_app, task} -> results[task] != nil end)

    done =
      done ++
        Enum.map(finished, fn {app, task} ->
          case results[task] do
            {:ok, status} -> {app, status}
            {:exit, reason} -> {app, reason}
          end
        end)

    unless running == [] do
      elapsed = System.monotonic_time(:second) - started

      Mix.shell().info(
        progress_line(slots, Enum.map(running, fn {name, task} -> {name, task.pid} end), elapsed)
      )
    end

    await_side_by_side(running, slots, started, done)
  end

  defp report_side_by_side(lane, _log, :not_started) do
    Mix.shell().error("  #{lane}: not started, an earlier lane failed")
  end

  defp report_side_by_side(lane, log, 0) do
    Mix.shell().info("  #{lane}: #{result_line(log)}")
  end

  defp report_side_by_side(lane, log, {:passes_alone, _tests}) do
    Mix.shell().error("  #{lane}: warned, its failed tests pass alone, full log at #{log}")
  end

  defp report_side_by_side(lane, log, {:quarantined, _status}) do
    Mix.shell().error(
      "  #{lane}: quarantined, each red file failed on an unrelated tree before, full log at #{log}"
    )
  end

  defp report_side_by_side(lane, log, {:base, _status}) do
    Mix.shell().error(
      "  #{lane}: base finding, the base's nightly failed its tests too, full log at #{log}"
    )
  end

  defp report_side_by_side(lane, log, {:fails_alone, status, _tests}),
    do: report_side_by_side(lane, log, status)

  defp report_side_by_side(lane, log, status) do
    Mix.shell().error("  #{lane} FAILED (#{failed_as(log, status)}), full log at #{log}\n")
    Mix.shell().error(failure_excerpt(log))
  end

  @ceiling_line ~r/over its ceiling of (\d+) MB \(GATEHOUSE_VM_CEILING\).*\n\s+processes \d+ MB, binary (\d+) MB/

  defp failed_as(log, 137) do
    case Regex.run(@ceiling_line, File.read!(log)) do
      [_, ceiling, binary] -> "vm ceiling #{ceiling} MB, binary #{binary} MB"
      nil -> "137"
    end
  end

  defp failed_as(log, {:env, _class, status}), do: failed_as(log, status)
  defp failed_as(_log, status), do: inspect(status)

  @result_line ~r/^(Result:|Finished in |\d+ (doctests?, )?(propert(y|ies), )?tests?, \d+ failures?)/

  defp result_line(log) do
    log
    |> File.stream!()
    |> Enum.filter(&Regex.match?(@result_line, &1))
    |> List.last()
    |> case do
      nil -> "green, but printed no result line -- see #{log}"
      line -> String.trim(line)
    end
  end

  defp failure_excerpt(log) do
    lines = log |> File.stream!() |> Enum.to_list()

    excerpt =
      case Enum.find_index(lines, &Regex.match?(~r/^\s+1\) (test|property|doctest)/, &1)) do
        nil -> Enum.take(lines, -60)
        index -> Enum.slice(lines, index, 200)
      end

    excerpt |> Enum.join() |> String.replace_invalid()
  end
end
