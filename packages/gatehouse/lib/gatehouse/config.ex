defmodule Gatehouse.Config do
  @moduledoc """
  Reads `.gatehouse.exs`, a keyword list at the project root evaluated the
  way `.credo.exs` is. An unknown key fails with the known ones listed. A
  module under `extensions:` implements `Gatehouse.Config.Section`, adds its
  key and validates its own section, and one that exports `defaults/0`
  supplies sections merged beneath the file key by key (`gates/FR-067`).
  While an extension is not loaded in this project, unknown keys pass
  unvalidated: the project that loads it validates them.
  """
  @moduledoc tier: :public

  require Logger

  @file_name ".gatehouse.exs"
  @keys [
    :base,
    :base_env,
    :readonly,
    :gates,
    :planner,
    :table,
    :docs,
    :tests,
    :bookkeeping,
    :append_only,
    :boundary,
    :compile_connected,
    :memory,
    :step_inputs,
    :skill_budget,
    :kit,
    :skills,
    :complexity,
    :registries,
    :package_surface,
    :graph,
    :mutation,
    :shell,
    :source_rules,
    :prompt_names,
    :rule_checks,
    :unwired,
    :doctests,
    :dsl_examples,
    :dsl_rules,
    :text,
    :ash_codegen,
    :sobelow,
    :heavy_run,
    :heavy,
    :ci,
    :budget,
    :vm_schedulers,
    :brief,
    :codemap,
    :generated,
    :maintain,
    :deps_audit,
    :repo,
    :events,
    :sessions,
    :prices,
    :prices_as_of,
    :lanes,
    :review,
    :preflight,
    :handback,
    :persons,
    :stores,
    :ceilings,
    :land,
    :merge_writers,
    :derived,
    :githooks,
    :extensions
  ]

  @knobs [
    {"GATEHOUSE_ACTOR", :text, nil, "Who is committing: agent, runner or person."},
    {"GATEHOUSE_ALL", :flag, nil, "Judge every project of the tree, not the changed ones."},
    {"GATEHOUSE_ALONE_RERUNS", :integer, "3", "How many times a failed test reruns alone."},
    {"GATEHOUSE_ALONE_WALL_S", :integer, "900", "Seconds a lane's alone reruns may take."},
    {"GATEHOUSE_BASE", :text, nil, "The ref the gates judge the diff against."},
    {"GATEHOUSE_BASE_RERUN", :flag, nil, "0 turns off the base rerun of a seed-following test."},
    {"GATEHOUSE_BASE_RERUN_DEADLINE", :integer, "600",
     "Seconds the base rerun of a test may take."},
    {"GATEHOUSE_BASE_RERUN_RUNS", :integer, "3", "How many times a test reruns at the base."},
    {"GATEHOUSE_BASE_REFRESH", :text, nil, "The command that refreshes a stale base."},
    {"GATEHOUSE_BASE_REFRESHES", :integer, "0", "How many refreshes the run has made."},
    {"GATEHOUSE_BUDGET_CORES", :integer, nil,
     "The cores the run budget counts; else the machine's."},
    {"GATEHOUSE_CHEAP_STEP_SECONDS", :integer, "60", "Seconds past which a step is not cheap."},
    {"GATEHOUSE_CHEAP_STOP", :flag, nil, "0 runs every step after a cheap red."},
    {"GATEHOUSE_CLOSURE", :text, nil,
     "The test closure mode, node or module; else `tests: [closure:]`."},
    {"GATEHOUSE_COMMIT_SHADOW", :flag, nil, "Run the commit gate in a shadow checkout."},
    {"GATEHOUSE_COMPILE_JOBS", :integer, "4", "Projects compiled at once before the test lanes."},
    {"GATEHOUSE_COVERAGE_DIR", :path, nil, "Where a coverage run writes each test VM's part."},
    {"GATEHOUSE_DB_CONNECTIONS", :integer, nil,
     "The database connections a run may hold at once on its shared cluster."},
    {"GATEHOUSE_DEFERRED", :text, nil,
     "run starts the deferred lanes of a lane table whatever the diff touched."},
    {"GATEHOUSE_DEPS_CACHE", :path, nil,
     "The shared deps/ and dependency builds, one per mix.lock; else <_loop>/deps-cache."},
    {"GATEHOUSE_DISK_FLOOR", :integer, nil,
     "Free disk in MB a run needs; 0 turns the check off."},
    {"GATEHOUSE_DOCKER_SCENARIO_GIB", :integer, nil,
     "GiB of memory one container scenario needs."},
    {"GATEHOUSE_DOCKER_TURNS", :integer, nil, "Container scenarios run at once."},
    {"GATEHOUSE_FAIL_FAST", :path, nil,
     "The stop file a push gate's heavy work is cancelled by."},
    {"GATEHOUSE_FLAKE_BUDGET", :text, nil, "off turns the flake budget's failures into reports."},
    {"GATEHOUSE_GATE_ENV_GUESS", :flag, nil,
     "Set by the commit hook: MIX_ENV is the gate environment recorded last, which the run checks."},
    {"GATEHOUSE_GATE_ENV_RERUN", :flag, nil,
     "set by a gate task for its rerun in the declared environment; that run never reruns"},
    {"GATEHOUSE_GATE_SLOT", :text, nil, "The gate slot a run holds."},
    {"GATEHOUSE_GATE_SLOTS", :integer, nil,
     "The size of the gate-slot pool; else sized from the machine."},
    {"GATEHOUSE_GATE_SLOT_GIB", :integer, "6", "GiB of memory one gate slot is counted as."},
    {"GATEHOUSE_GATE_SLOT_RETRY_MS", :integer, "500",
     "Milliseconds between tries for a free gate slot."},
    {"GATEHOUSE_HEAP_CAP", :integer, nil,
     "Heap cap in MB for a rule and a step; else 1 GB and 4 GB."},
    {"GATEHOUSE_HEAVY_CLASS", :text, nil,
     "The lane gate's class of a heavy run: main or land go first, else lane."},
    {"GATEHOUSE_HEAVY_PORT", :integer, "47047", "The port of the first heavy-run seat."},
    {"GATEHOUSE_HEAVY_ROUTE", :text, nil, "Why a queued heavy run was sent to another seat."},
    {"GATEHOUSE_HEAVY_RUN", :text, nil, "The token of the heavy run the process is inside."},
    {"GATEHOUSE_HEAVY_RUNS", :integer, nil, "How many heavy-run seats the product has."},
    {"GATEHOUSE_HEAVY_SEATS", :path, nil, "The host file listing the remote heavy-run seats."},
    {"GATEHOUSE_HEAVY_WAIT_MS", :integer, nil, "How long a heavy run waits for its seat."},
    {"GATEHOUSE_HOST_HEAVY_PORT", :integer, "47000", "The port of the first host-wide seat."},
    {"GATEHOUSE_HOST_HEAVY_RUNS", :integer, nil,
     "How many seats the host shares across products."},
    {"GATEHOUSE_IMAGE_DIGEST", :text, nil, "The image digest of a container run."},
    {"GATEHOUSE_KEEP_GOING", :flag, nil, "0 stops a run at its first red; else it goes on."},
    {"GATEHOUSE_LANE_CASES", :integer, nil, "The --max-cases of a test lane."},
    {"GATEHOUSE_LANE_RUN", :text, nil,
     "The run a test lane's processes carry, by which its leftovers end."},
    {"GATEHOUSE_LANE_RSS_CAP", :integer, "4096", "Resident memory cap in MB of a test lane."},
    {"GATEHOUSE_LOADAVG", :path, nil, "A load file read in place of the machine's load."},
    {"GATEHOUSE_LOAD_PER_CPU", :text, "1.5", "Load per CPU above which a seat is overloaded."},
    {"GATEHOUSE_LOAD_SAMPLE_MS", :integer, "15000", "Milliseconds between load samples."},
    {"GATEHOUSE_LOCAL_ONLY", :flag, nil, "1 uses only this machine's seats."},
    {"GATEHOUSE_LOOP", :flag, nil, "Set while the coding loop drives the session."},
    {"GATEHOUSE_LOOP_RUN", :text, nil,
     "The loop run a runner commit names in its Loop-Run trailer."},
    {"GATEHOUSE_MACHINE_GLOBAL_AT_ONCE", :integer, nil,
     "Machine-global items run at once beside a lane's item."},
    {"GATEHOUSE_MACHINE_SLOT", :text, nil, "The machine slot a child lane holds."},
    {"GATEHOUSE_MACHINE_SLOTS", :integer, nil, "The machine's slots; else its schedulers."},
    {"GATEHOUSE_MEM_RESERVE", :integer, nil,
     "Memory in MB kept free; else a tenth of the machine or of the control group that binds."},
    {"GATEHOUSE_MIRROR_AHEAD_OK", :flag, nil, "1 accepts a base mirror ahead of its ref."},
    {"GATEHOUSE_MUTANT_CATCH", :path, nil,
     "The file a mutant run records its catching tests in."},
    {"GATEHOUSE_NARROWED_BY", :text, nil,
     "Who signs the narrowing an approval is committing: person or orchestrator."},
    {"GATEHOUSE_OVERLOAD_WAIT_MS", :integer, "600000",
     "How long an overloaded seat is waited for."},
    {"GATEHOUSE_PARTS", :flag, nil,
     "1 lets a selection longer than the wall send parts to other hosts under GATEHOUSE_LOCAL_ONLY=1."},
    {"GATEHOUSE_PASS_STORE", :path, nil,
     "The directory a relative pass store lives under; else the git dir."},
    {"GATEHOUSE_PERSON_TASK", :flag, nil,
     "1 marks a person task's own commit, whose Approved-By trailer commit-msg keeps."},
    {"GATEHOUSE_PHASE_LOG", :flag, nil, "1 logs each heavy-run phase with its time."},
    {"GATEHOUSE_PRECOMMIT_JOB", :text, nil,
     "The submitting worktree, tree and job id for a detached local precommit."},
    {"GATEHOUSE_PRECOMMIT_FIRST_RED", :flag, nil,
     "1 makes a precommit's first red start no further step under GATEHOUSE_KEEP_GOING=0."},
    {"GATEHOUSE_PREPUSH_BY", :text, nil,
     "The grant holder of an agent's prepush: loop-train, loop-verdict or orchestrator."},
    {"GATEHOUSE_PROC", :path, nil, "A directory read in place of /proc by the host's admission."},
    {"GATEHOUSE_PROGRESS_DIR", :path, nil, "Where a run names the alone reruns it has pending."},
    {"GATEHOUSE_PRUNE_BUDGET_SECONDS", :integer, nil,
     "Seconds after which a lane prune starts no further worktree; the seat prune shares 2700."},
    {"GATEHOUSE_PUSH_DRAFT", :text, nil,
     "The draft heads a push carries, for the approved-edit check."},
    {"GATEHOUSE_PUSH_REMOTE", :text, nil,
     "The remote a push goes to, for the approved-edit check."},
    {"GATEHOUSE_RERUNS_UNTIL", :integer, nil, "The Unix time after which no alone rerun starts."},
    {"GATEHOUSE_ROOM", :path, nil, "The host's waiting room of starts."},
    {"GATEHOUSE_RUN_WEIGHT", :integer, nil, "The cores one run weighs against the budget cores."},
    {"GATEHOUSE_SEAT", :text, nil, "The seat name a published prepush verdict carries."},
    {"GATEHOUSE_SEATS", :integer, nil, "The seats a run's schedulers are split across."},
    {"GATEHOUSE_SEAT_CPUS", :integer, nil, "A CPU count in place of the machine's."},
    {"GATEHOUSE_SEAT_GARBAGE_HOURS", :integer, "6",
     "Age in hours past which the seat prune removes aborted-fetch files."},
    {"GATEHOUSE_SEAT_REPORT_MS", :integer, "20000",
     "Milliseconds after which a remote seat call fails."},
    {"GATEHOUSE_SHARED_PASSES", :text, nil,
     "A read-only pass store, a path or HOST:PATH, merged before a selection."},
    {"GATEHOUSE_STEP_SILENT_S", :integer, "900",
     "Seconds a running step may print nothing before it is stopped red; 0 never."},
    {"GATEHOUSE_TASK_GATE", :path, nil,
     "The runner's task gate result file naming the Caught-by tests that ran green."},
    {"GATEHOUSE_TEST_CASES", :integer, nil, "Pins the cases a test run is sized for."},
    {"GATEHOUSE_TEST_LANES", :integer, nil, "Pins the test lanes run at once."},
    {"GATEHOUSE_TEST_PARTITIONS", :integer, nil, "Pins the partitions of a test lane."},
    {"GATEHOUSE_TEST_PASSES", :path, nil, "The run file the test recorder writes."},
    {"GATEHOUSE_TIERS", :text, nil, "off adds no tier needs to the steps."},
    {"GATEHOUSE_TIME_BUDGET", :text, "report",
     "enforce lets the time budget refuse a hand-back."},
    {"GATEHOUSE_VM_CEILING", :integer, nil, "The VM memory ceiling in MB."},
    {"GATEHOUSE_VM_SCHEDULERS", :integer, nil, "The schedulers a run's VM gets."},
    {"GATEHOUSE_WARNS_AHEAD", :integer, "0",
     "Days past today a run judges end dates at; the train sets 1."},
    {"GATEHOUSE_YAML_CACHE", :path, nil, "Where parsed contracts are kept; off keeps none."}
  ]
  @knob_names Map.new(@knobs, fn {name, kind, default, doc} ->
                {name, %{name: name, kind: kind, default: default, doc: doc}}
              end)

  @doc """
  The project root: the `:root` override, else the nearest directory at or
  above the working directory holding `.gatehouse.exs`, else the working
  directory.
  """
  def root, do: override(:root) || find(File.cwd!())

  # The seams a test sets, all in the one `:gatehouse, :overrides` keyword: `:root`, `:base` (the ref
  # `Gatehouse.Base.with_ref/2` scopes), `:base_mirror`, `:base_env` (a value or `:unset`), `:step_run_id`,
  # `:cache_dir`, `:file_reader` (for `Gatehouse.SourceCache.read/1`), `:docker_free_bytes` (a reading or a
  # list of them), `:docker_reclaim` (a prune runner), `:disk_free_bytes`, `:disk_floor_env` (a value or
  # `:unset`), `:cheap_env` (a map), `:heavy_port`, `:heavy_runs`, `:loadavg` (a load file or a number),
  # `:env` (a map), `:host_seats`, `:docker`, `:git`, `:mix` and `:shellcheck` (executables), `:ps_command`
  # (`{executable, args}`), `:mix_test` (for `Gatehouse.Tests.ReachReplay`), `:land_proof`
  # (`Gatehouse.OpenSpec.Land.Steps`), `:land_now` (a `DateTime` clock), `:vm_started_at` (Unix seconds) and `:ready_cmd` (the command runner
  # of `Gatehouse.OpenSpec.WorktreeReady`). A seam is node-wide (`put_override/2`) or scoped (`put_scoped/2`):
  # a scoped value lives in the setting process, reaches the processes naming it in `$callers` or `$ancestors`
  # and those it lends it to with `lend/1`, ends with it, and wins over the node-wide one.
  @scoped {__MODULE__, :scoped}
  @lent __MODULE__.Lent

  @doc false
  @spec override(atom()) :: term()
  def override(key) do
    case scoped(key) do
      {:ok, value} -> value
      :error -> Keyword.get(overrides(), key)
    end
  end

  @doc false
  @spec put_scoped(atom(), term()) :: :ok
  def put_scoped(key, value) do
    Process.put(@scoped, Map.put(Process.get(@scoped, %{}), key, value))
    unless :persistent_term.get(@scoped, false), do: :persistent_term.put(@scoped, true)
    :ok
  end

  @doc """
  Runs `fun` with `key` scoped to `value` in the calling process, the
  process's own earlier scoped value back after it. Only the caller and the
  processes that name it see the value, so two runs side by side on one node
  each read their own.
  """
  @spec with_scoped(atom(), term(), (-> result)) :: result when result: term()
  def with_scoped(key, value, fun) do
    previous = Map.fetch(Process.get(@scoped, %{}), key)
    put_scoped(key, value)

    try do
      fun.()
    after
      scoped = Process.get(@scoped, %{})

      case previous do
        {:ok, value} -> Process.put(@scoped, Map.put(scoped, key, value))
        :error -> Process.put(@scoped, Map.delete(scoped, key))
      end
    end
  end

  @doc false
  @spec lend(pid()) :: :ok
  def lend(pid) when is_pid(pid), do: ask(holder(), {:lend, pid, self()})

  @doc false
  @spec lent_rows(pid()) :: [{pid(), pid()}]
  def lent_rows(owner) do
    case Process.whereis(@lent) do
      nil -> []
      holder -> ask(holder, {:rows, owner})
    end
  end

  defp scoped(key) do
    if :persistent_term.get(@scoped, false) do
      Enum.find_value(chain(), :error, &scoped_in(&1, key))
    else
      :error
    end
  end

  defp chain do
    own = [self() | Process.get(:"$callers", [])] ++ ancestors()
    own ++ Enum.flat_map(own, &lenders/1)
  end

  defp ancestors do
    Process.get(:"$ancestors", [])
    |> Enum.map(fn
      pid when is_pid(pid) -> pid
      name -> Process.whereis(name)
    end)
    |> Enum.filter(&is_pid/1)
  end

  defp lenders(pid) do
    if :ets.whereis(@lent) == :undefined,
      do: [],
      else: for({_, owner} <- :ets.lookup(@lent, pid), do: owner)
  end

  defp scoped_in(pid, key) when pid == self(),
    do: fetch(Process.get(@scoped), key)

  defp scoped_in(pid, key) do
    case Process.info(pid, {:dictionary, @scoped}) do
      {_, map} -> fetch(map, key)
      _ended -> nil
    end
  end

  defp fetch(map, key) when is_map(map) do
    case Map.fetch(map, key) do
      {:ok, value} -> {:ok, value}
      :error -> nil
    end
  end

  defp fetch(_none, _key), do: nil

  # ⚠️ One unlinked holder per node owns the lent table and drops an owner's rows when the
  # owner ends. Whoever registers first is the holder.
  defp holder do
    case Process.whereis(@lent) do
      nil ->
        caller = self()
        ref = make_ref()

        spawn(fn ->
          registered =
            try do
              Process.register(self(), @lent)
            rescue
              ArgumentError -> false
            end

          send(caller, ref)

          if registered do
            :ets.new(@lent, [:named_table, :public, :bag, read_concurrency: true])
            hold()
          end
        end)

        receive do: (^ref -> holder())

      pid ->
        pid
    end
  end

  defp hold do
    receive do
      {from, ref, {:lend, pid, owner}} ->
        Process.monitor(owner)
        :ets.insert(@lent, {pid, owner})
        send(from, {ref, :ok})

      {from, ref, {:rows, owner}} ->
        send(from, {ref, :ets.match_object(@lent, {:_, owner})})

      {:DOWN, _, :process, owner, _} ->
        :ets.match_delete(@lent, {:_, owner})
    end

    hold()
  end

  defp ask(holder, message) do
    ref = Process.monitor(holder)

    send(holder, {self(), ref, message})

    receive do
      {^ref, reply} ->
        Process.demonitor(ref, [:flush])
        reply

      {:DOWN, ^ref, :process, _, reason} ->
        exit({:gatehouse_lent_holder_down, reason})
    end
  end

  @doc """
  The environment knobs: one map per `GATEHOUSE_*` name with its `:kind`
  (`:integer`, `:flag`, `:text` or `:path`), `:default` (a display string or
  nil) and `:doc`, sorted by name.
  """
  @spec knobs() :: [%{name: String.t(), kind: atom(), default: String.t() | nil, doc: String.t()}]
  def knobs, do: @knob_names |> Map.values() |> Enum.sort_by(& &1.name)

  @doc """
  The OS variable `name`, read through the `:env` override first: a map of
  names to values, where a nil value reads as unset. A `GATEHOUSE_*` name the
  knob table does not hold raises naming `knobs/0`; other variables read as is.
  """
  @spec env(String.t()) :: String.t() | nil
  def env(name) do
    known?(name) ||
      raise ArgumentError, "#{name} is not in the knob table `Gatehouse.Config.knobs/0`"

    case Map.fetch(override(:env) || %{}, name) do
      {:ok, value} -> value
      :error -> System.get_env(name)
    end
  end

  defp known?("GATEHOUSE_" <> _ = name), do: Map.has_key?(@knob_names, name)
  defp known?(_other), do: true

  @doc "The `:env` override as a child process's `env:` list, nil unsetting."
  @spec child_env() :: [{String.t(), String.t() | nil}]
  def child_env, do: Map.to_list(override(:env) || %{})

  @doc false
  @spec put_override(atom(), term()) :: :ok
  def put_override(key, value), do: update(&Keyword.put(&1, key, value))

  @doc false
  @spec delete_override(atom()) :: :ok
  def delete_override(key), do: update(&Keyword.delete(&1, key))

  @doc false
  @spec with_override(atom(), term(), (-> result)) :: result when result: term()
  def with_override(key, value, fun) do
    previous = Keyword.fetch(overrides(), key)
    put_override(key, value)

    try do
      fun.()
    after
      case previous do
        {:ok, value} -> put_override(key, value)
        :error -> delete_override(key)
      end
    end
  end

  defp overrides, do: Application.get_env(:gatehouse, :overrides, [])

  # ⚠️ One keyword in one env key, so a change is read-modify-write: take a lock, or two
  # tests setting different seams could lose one.
  defp update(fun) do
    :global.trans({{__MODULE__, :overrides}, self()}, fn ->
      Application.put_env(:gatehouse, :overrides, fun.(overrides()))
    end)
  end

  defp find(dir) do
    cond do
      File.regular?(Path.join(dir, @file_name)) -> dir
      Path.dirname(dir) == dir -> File.cwd!()
      true -> find(Path.dirname(dir))
    end
  end

  @doc "The Ash domains `app` names in its env."
  def ash_domains(app) do
    _ = Application.load(app)
    Application.get_env(app, :ash_domains, [])
  end

  @doc "The path of `.gatehouse.exs` under `root`."
  def path(root \\ root()), do: Path.join(root, @file_name)

  @doc """
  The validated config under `root`, each extension's `defaults/0` merged
  beneath the file (`gates/FR-067`); `[]` when the file is absent.
  """
  def read(root \\ root()) do
    case eval(root) do
      nil -> []
      config -> config |> with_defaults() |> validate()
    end
  end

  @doc """
  `:ok` when `read/1` loads the file under `root` with the running code and
  every extension's validation, else `{:error, message}` naming the file and
  the refusal (`gates/FR-2001`).
  """
  @spec check(Path.t()) :: :ok | {:error, String.t()}
  def check(root) do
    _ = read(root)
    :ok
  rescue
    e -> {:error, "#{path(root)}: " <> Exception.message(e)}
  end

  @doc """
  The value at the key path `path` under `root` and its source: `"file"`,
  `{:extension, module}` for a value an extension's `defaults/0` supplies,
  or `:error` when neither holds it.
  """
  @spec explain([atom()], Path.t()) :: {:ok, term(), String.t() | {:extension, module()}} | :error
  def explain(path, root \\ root()) do
    file = eval(root)

    with {:ok, value} <- fetch_path(read(root), path) do
      if is_list(file) and fetch_path(file, path) != :error,
        do: {:ok, value, "file"},
        else: {:ok, value, owner(file, path)}
    end
  end

  defp eval(root) do
    file = path(root)

    if File.regular?(file) do
      {config, _} = Code.eval_file(file)
      config
    end
  end

  defp with_defaults(config) when is_list(config) do
    if Keyword.keyword?(config) do
      defaults = extension_defaults(config)
      collisions!(defaults)

      defaults
      |> Enum.reduce([], fn {_module, rows}, acc -> deep_merge(acc, rows) end)
      |> deep_merge(config)
    else
      config
    end
  end

  defp with_defaults(other), do: other

  defp extension_defaults(config) do
    for module <- List.wrap(Keyword.get(config, :extensions, [])),
        is_atom(module),
        Code.ensure_loaded?(module),
        function_exported?(module, :defaults, 0),
        do: {module, module.defaults()}
  end

  defp collisions!(defaults) do
    leaves = for {module, rows} <- defaults, path <- leaves(rows, []), do: {path, module}

    for {path, a} <- leaves,
        {other, b} <- leaves,
        a < b,
        List.starts_with?(path, other) or List.starts_with?(other, path) do
      key = Enum.map_join(Enum.min_by([path, other], &length/1), ".", &to_string/1)

      raise ArgumentError,
            "#{@file_name}: extensions #{inspect(a)} and #{inspect(b)} both default #{key}"
    end

    :ok
  end

  defp leaves(rows, prefix) do
    Enum.flat_map(rows, fn {key, value} ->
      path = prefix ++ [key]
      if nested?(value), do: leaves(value, path), else: [path]
    end)
  end

  defp owner(file, path) do
    defaults = if is_list(file) and Keyword.keyword?(file), do: extension_defaults(file), else: []

    Enum.find_value(defaults, :error, fn {module, rows} ->
      held = leaves(rows, [])

      if Enum.any?(held, &(List.starts_with?(&1, path) or List.starts_with?(path, &1))),
        do: {:extension, module}
    end)
  end

  defp deep_merge(default, own) do
    Keyword.merge(default, own, fn _key, below, above ->
      if nested?(below) and nested?(above), do: deep_merge(below, above), else: above
    end)
  end

  defp nested?(value), do: is_list(value) and value != [] and Keyword.keyword?(value)

  defp fetch_path(value, []), do: {:ok, value}

  defp fetch_path(rows, [key | rest]) do
    with true <- nested?(rows),
         {:ok, value} <- Keyword.fetch(rows, key) do
      fetch_path(value, rest)
    else
      _absent -> :error
    end
  end

  @doc "`config` validated against the known keys and each extension's section."
  def validate(config) when is_list(config) do
    {extensions, unloaded} =
      Enum.split_with(Keyword.get(config, :extensions, []), &Code.ensure_loaded?/1)

    sections = Enum.filter(extensions, &function_exported?(&1, :key, 0))
    keys = @keys ++ Enum.map(sections, & &1.key())

    config = if unloaded == [], do: Keyword.validate!(config, keys), else: config

    Enum.reduce(sections, config, fn module, acc ->
      key = module.key()
      if Keyword.has_key?(acc, key), do: Keyword.update!(acc, key, &module.validate/1), else: acc
    end)
  end

  def validate(other),
    do: raise(ArgumentError, "#{@file_name} must return a keyword list, got: #{inspect(other)}")

  @doc """
  The value of `key` under `root`, else `default`. Only `key`'s own section
  is validated; a top-level key this code does not know (a newer
  `.gatehouse.exs` read by a running VM) is left out with a warning, where
  `read/1` fails on it.
  """
  @doc extension_point: [
         [
           key: :readonly,
           id: "verification/FR-1003",
           contributors: [:product],
           merge: :append,
           tier: :public,
           # An atom, not an alias: the test kit depends on Gatehouse.
           contract_test: :"Elixir.LagrangeTestKit.ExtensionPointCase",
           since: "1.0"
         ]
       ]
  def get(key, default \\ nil, root \\ root()), do: Keyword.get(read_key(root, key), key, default)

  defp read_key(root, key) do
    case eval(root) do
      nil ->
        []

      config when not is_list(config) ->
        validate(config)

      config ->
        config = with_defaults(config)

        {extensions, unloaded} =
          Enum.split_with(Keyword.get(config, :extensions, []), &Code.ensure_loaded?/1)

        sections = Enum.filter(extensions, &function_exported?(&1, :key, 0))
        known = @keys ++ Enum.map(sections, & &1.key())
        unknown = if unloaded == [], do: Enum.uniq(Keyword.keys(config) -- known), else: []

        if unknown != [],
          do:
            Logger.warning(
              "#{path(root)}: unknown keys #{inspect(unknown)} left out of this read"
            )

        config = Keyword.drop(config, unknown)
        module = Enum.find(sections, &(&1.key() == key))

        if module && Keyword.has_key?(config, key),
          do: Keyword.update!(config, key, &module.validate/1),
          else: config
    end
  end

  @doc "The section `key` under `root` as a keyword list, `[]` when absent."
  def section(key, root \\ root()), do: get(key, [], root)
end
