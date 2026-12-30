defmodule Gatehouse.Tests.Recorder do
  @moduledoc """
  The ExUnit formatter that records passes and reports closure misses.
  `GATEHOUSE_TEST_PASSES`, or the `:run` option, names the run file `mix gatehouse.affected` and
  `mix gatehouse.lanes --full` write: the store, each test file's key computed before the run,
  and the directory misses go to.

  A file is recorded once every test module it defines has finished, at least one of its tests
  passed and none failed, a second after its last module ended, so a run that is stopped or
  killed later keeps the passes, skips and times of the files it finished; the end of the suite
  records the rest, and a file that fails after its pass was recorded loses it (`testing/FR-2045`).
  A file holding `machine_global` and plain tests passes in two lanes, each excluding the other's
  part, and is recorded once both parts have passed. A file every test of which was excluded or
  skipped is recorded as a skip, which `mix gatehouse.affected` does not select again and which is
  never a closure miss, and so is a file whose modules ran and define no test (`testing/FR-1510`).
  A file some of whose derived tests the run left out (`testing/FR-1271`) records neither a pass
  nor a time. A duration is stored under the tier of the parts that passed (`testing/FR-1511`).
  Every file whose tests ran and none failed, `machine_global` ones too, has
  its modules' wall time recorded (`Gatehouse.Tests.Store.record_duration/4`); each test that
  passed or failed has its own (`Gatehouse.Tests.Store.record_test_durations/3`) and one run in
  its week (`Gatehouse.Tests.FlakeRate.record_runs/3`).
  """
  @moduledoc tier: :extension
  use GenServer

  alias Gatehouse.Tests.Derived

  @doc """
  Holds the test VM under `Gatehouse.Ceiling` with the heap cap
  (`verification/FR-1179`), and adds the recorder to ExUnit's formatters
  when `GATEHOUSE_TEST_PASSES` is set. A light run never waits on a heavy
  run (`testing/FR-935`). First it clears the caller's gate and loop
  variables (`Gatehouse.Tests.CallerEnv`, `testing/FR-1404`) and the
  caller's git environment (`Gatehouse.Tests.GitEnv`): no variable names a
  repository (`testing/FR-9160`), and every `git` the VM starts reads, in
  place of the host's user, XDG and system config, only
  `priv/test_gitconfig`, a fixed identity (`testing/FR-1443`). With
  `GATEHOUSE_COVERAGE_DIR` set, it also starts the coverage recording
  (`Gatehouse.Tests.CoverageRecorder.attach/2`).
  """
  def attach do
    Gatehouse.Tests.CallerEnv.clear()
    Gatehouse.Tests.GitEnv.isolate()
    Gatehouse.Ceiling.start(heap: true)

    if path = Gatehouse.Config.env("GATEHOUSE_TEST_PASSES") do
      configuration = ExUnit.configuration()
      formatters = configuration[:formatters] || [ExUnit.CLIFormatter]
      run = path |> File.read!() |> :erlang.binary_to_term()

      ExUnit.configure(
        formatters: formatters ++ [__MODULE__],
        exclude: Keyword.get(configuration, :exclude, []) ++ Derived.exclude(run)
      )

      Gatehouse.CodeLinks.attach(run)
    end

    if dir = Gatehouse.Config.env("GATEHOUSE_COVERAGE_DIR"),
      do: Gatehouse.Tests.CoverageRecorder.attach(dir, Gatehouse.Config.root())

    :ok
  end

  @impl GenServer
  def init(opts) do
    run =
      (opts[:run] || Gatehouse.Config.env("GATEHOUSE_TEST_PASSES"))
      |> File.read!()
      |> :erlang.binary_to_term()

    {:ok,
     %{
       run: run,
       files: %{},
       started: %{},
       times: %{},
       loads: %{},
       tests: %{},
       failed: %{},
       finished: MapSet.new(),
       pending: %{},
       flushing?: false,
       recorded: MapSet.new(),
       timed: MapSet.new(),
       env: nil,
       interrupted?: false
     }}
  end

  @impl GenServer
  def handle_cast({:test_finished, %ExUnit.Test{tags: tags, state: state} = test}, acc) do
    outcome = outcome(state)

    {:noreply,
     acc
     |> note(tags[:file], outcome, tags[:machine_global])
     |> narrow(tags)
     |> time_test(test, outcome)
     |> fail(test, outcome)}
  end

  def handle_cast({:module_started, %ExUnit.TestModule{name: name}}, acc) do
    {:noreply, put_in(acc.started[name], System.monotonic_time(:millisecond))}
  end

  def handle_cast(
        {:module_finished,
         %ExUnit.TestModule{name: name, file: file, state: state, tests: tests}},
        acc
      ) do
    {started, acc} = pop_in(acc.started[name])
    acc = acc |> time(file, started) |> Map.update!(:finished, &MapSet.put(&1, name))

    acc =
      case {state, tests} do
        {{:failed, _}, _} -> note(acc, file, :failed, false)
        {nil, []} -> note(acc, file, :skipped, false)
        _ -> acc
      end

    {:noreply, pend(acc, file)}
  end

  def handle_cast({:sigquit, _}, acc), do: {:noreply, %{acc | interrupted?: true}}

  def handle_cast({:suite_finished, _times}, %{interrupted?: false} = acc) do
    finish(acc)
    {:noreply, acc}
  end

  def handle_cast(_event, acc), do: {:noreply, acc}

  @settle_ms 1_000

  @impl GenServer
  def handle_info(:flush, acc) do
    now = System.monotonic_time(:millisecond)
    {due, waiting} = Map.split_with(acc.pending, fn {_file, at} -> now - at >= @settle_ms end)
    acc = %{acc | pending: waiting, flushing?: false}
    modules = if due == %{}, do: %{}, else: loaded_modules()

    acc =
      Enum.reduce(Map.keys(due), acc, fn file, acc ->
        if done?(file, Map.get(modules, file, []), acc.finished),
          do: record_now(acc, file),
          else: acc
      end)

    {:noreply, schedule(acc)}
  end

  def handle_info(_message, acc), do: {:noreply, acc}

  defp pend(acc, nil), do: acc

  defp pend(acc, file) do
    schedule(put_in(acc.pending[Path.expand(file)], System.monotonic_time(:millisecond)))
  end

  defp schedule(%{flushing?: false, pending: pending} = acc) when pending != %{} do
    Process.send_after(self(), :flush, @settle_ms)
    %{acc | flushing?: true}
  end

  defp schedule(acc), do: acc

  # Every loaded module by the file that defines it, without the module the compiler itself
  # loads to evaluate a file.
  defp loaded_modules do
    for {module, _} <- :code.all_loaded(),
        function_exported?(module, :__info__, 1),
        source = module.module_info(:compile)[:source],
        reduce: %{} do
      acc -> Map.update(acc, Path.expand(to_string(source)), [module], &[module | &1])
    end
  end

  # A file is done once every module it defines is loaded (a file still compiling may have run
  # its first module only) and every test module among them has finished.
  defp done?(file, modules, finished) do
    defined =
      case File.read(file) do
        {:ok, source} -> defined(Code.string_to_quoted(source))
        {:error, _} -> 0
      end

    length(modules) >= defined and
      modules
      |> Enum.filter(&function_exported?(&1, :__ex_unit__, 0))
      |> Enum.all?(&MapSet.member?(finished, &1))
  end

  # The modules a source defines at its load: none of a string's or a `quote`'s.
  defp defined({:ok, ast}) do
    {_ast, count} =
      Macro.prewalk(ast, 0, fn
        {:quote, _, _}, count -> {nil, count}
        {:defmodule, _, [_name, _body]} = node, count -> {node, count + 1}
        node, count -> {node, count}
      end)

    count
  end

  defp defined({:error, _}), do: 0

  defp record_now(%{run: run} = acc, file) do
    done = Map.take(acc.files, [file])
    key = run.keys[file]
    held? = key != nil and Gatehouse.Tests.Store.passed?(run.store, key)
    env = acc.env || Gatehouse.Tests.HostEnvironment.capture(run.root)

    record_times(run, done, acc)
    unless held?, do: record_passes(run, done, env)

    acc = %{acc | env: env, timed: MapSet.put(acc.timed, file)}

    if key != nil and not held? and Enum.any?(done, fn {_file, entry} -> passed?(entry) end),
      do: update_in(acc.recorded, &MapSet.put(&1, file)),
      else: acc
  end

  defp outcome(nil), do: :passed
  defp outcome({:failed, _}), do: :failed
  defp outcome({:invalid, _}), do: :failed
  defp outcome(_skipped_or_excluded), do: :skipped

  defp time_test(acc, %{tags: %{file: file}} = test, outcome)
       when is_binary(file) and outcome in [:passed, :failed] and is_integer(test.time) do
    file = Path.expand(file)
    ms = div(test.time, 1000)

    update_in(
      acc.tests,
      &Map.update(&1, file, %{test.name => ms}, fn t -> Map.put(t, test.name, ms) end)
    )
  end

  defp time_test(acc, _test, _outcome), do: acc

  defp fail(acc, %{tags: %{file: file}, name: name}, :failed) when is_binary(file),
    do: update_in(acc.failed, &Map.update(&1, Path.expand(file), [name], fn n -> [name | n] end))

  defp fail(acc, _test, _outcome), do: acc

  defp time(acc, nil, _started), do: acc
  defp time(acc, _file, nil), do: acc

  defp time(acc, file, started) do
    elapsed = System.monotonic_time(:millisecond) - started
    file = Path.expand(file)
    load = Gatehouse.Tests.Store.load_factor()

    %{
      acc
      | times: Map.update(acc.times, file, elapsed, &(&1 + elapsed)),
        loads: Map.update(acc.loads, file, load, &max(&1, load))
    }
  end

  # A file with a derived test left out proves only a part of itself.
  defp narrow(acc, %{file: file} = tags) when is_binary(file) do
    if Derived.skipped?(acc.run, tags),
      do: put_in(acc.files[Path.expand(file)][:narrowed?], true),
      else: acc
  end

  defp narrow(acc, _tags), do: acc

  defp note(acc, nil, _outcome, _machine_global), do: acc

  defp note(acc, file, outcome, machine_global) do
    file = Path.expand(file)
    part = if machine_global in [true, "true"], do: "global", else: "plain"

    entry =
      Map.get(acc.files, file, %{
        passed: 0,
        failed: 0,
        skipped: 0,
        parts: MapSet.new(),
        passed_parts: MapSet.new(),
        failed_parts: MapSet.new()
      })

    entry =
      entry
      |> Map.update!(outcome, &(&1 + 1))
      |> Map.update!(:parts, &MapSet.put(&1, part))
      |> Map.update!(:passed_parts, &if(outcome == :passed, do: MapSet.put(&1, part), else: &1))
      |> Map.update!(:failed_parts, &if(outcome == :failed, do: MapSet.put(&1, part), else: &1))

    %{acc | files: Map.put(acc.files, file, entry)}
  end

  defp finish(%{run: run, files: files} = acc) do
    forget_failed(run, files, acc.recorded)
    record_times(run, Map.drop(files, MapSet.to_list(acc.timed)), acc)
    record_failures(run.store, run.root, files)

    failed_keys =
      for {file, %{failed: failed}} <- files, failed > 0, key = run.keys[file], do: {file, key}

    misses = Gatehouse.Tests.Store.misses(run.store, Enum.map(failed_keys, &elem(&1, 1)))
    missed = for {file, key} <- failed_keys, key in misses, do: {file, key}
    write_misses(run, missed)
    record_flakes(run, missed, acc.failed)
    record_runs(run, acc.tests)
    record_passes(run, files, acc.env || Gatehouse.Tests.HostEnvironment.capture(run.root))
  end

  defp forget_failed(run, files, recorded) do
    for file <- recorded, entry = files[file], entry.failed > 0, key = run.keys[file] do
      Gatehouse.Tests.Store.forget(run.store, key)

      for part <- entry.failed_parts,
          do: Gatehouse.Tests.Store.forget(run.store, "#{key}.#{part}")
    end
  end

  defp record_runs(run, tests) do
    counts =
      for {file, named} <- tests,
          name <- Map.keys(named),
          into: %{},
          do: {Gatehouse.Tests.Flake.key(run.root, file, name), 1}

    Gatehouse.Tests.FlakeRate.record_runs(run.store, counts, Date.utc_today())
  end

  defp record_times(run, files, %{times: times, loads: loads, tests: tests}) do
    for {file, named} <- Map.take(tests, Map.keys(files)) do
      Gatehouse.Tests.Store.record_test_durations(
        run.store,
        Path.relative_to(file, run.root),
        Map.new(named, fn {name, ms} -> {to_string(name), ms} end),
        Map.get(loads, file, 1.0)
      )
    end

    for {file, entry} <- files,
        passed?(entry),
        ms = times[file] do
      tier = if "global" in entry.passed_parts, do: :machine_global, else: :plain

      Gatehouse.Tests.Store.record_duration(
        run.store,
        Path.relative_to(file, run.root),
        tier,
        ms,
        Map.get(loads, file, 1.0)
      )
    end
  end

  defp write_misses(_run, []), do: :ok

  defp write_misses(run, missed) do
    File.mkdir_p!(run.misses)
    path = Path.join(run.misses, "#{System.unique_integer([:positive])}-#{:os.getpid()}")

    File.write!(
      path,
      Enum.map(missed, fn {file, _key} -> [Path.relative_to(file, run.root), ?\n] end)
    )
  end

  # A test failing in a file whose closure key has a recorded pass, with nothing it depends
  # on changed: a `recorder` flake.
  defp record_flakes(run, missed, failed) do
    flakes =
      for {file, key} <- missed,
          name <- Enum.reverse(Map.get(failed, file, [])),
          do: {Gatehouse.Tests.Flake.key(run.root, file, name), %{"key" => key}}

    if flakes != [], do: Gatehouse.Tests.Flake.record(run.root, "recorder", flakes)
  end

  defp record_passes(run, files, env) do
    for {file, entry} <- files,
        passed?(entry),
        key = run.keys[file] do
      record_pass(run, file, key, entry, env)
    end

    for {file, entry} <- files,
        not narrowed?(entry),
        entry.failed + entry.passed == 0,
        entry.skipped > 0,
        "global" not in entry.parts,
        key = run.keys[file] do
      Gatehouse.Tests.Store.record_skip(run.store, key)
    end
  end

  defp passed?(entry), do: entry.passed > 0 and entry.failed == 0 and not narrowed?(entry)
  defp narrowed?(entry), do: Map.get(entry, :narrowed?, false)

  # A file part that failed gets a failure record, and a part that passed
  # with no failure loses it (`testing/FR-1073`). By path, so a fix that
  # changes the key still finds last run's failure.
  defp record_failures(store, root, files) do
    for {file, entry} <- files do
      path = Path.relative_to(file, root)

      for part <- entry.failed_parts,
          do: Gatehouse.Tests.Store.record_failure(store, path, part)

      for part <- MapSet.difference(entry.passed_parts, entry.failed_parts),
          do: Gatehouse.Tests.Store.clear_failure(store, path, part)
    end
  end

  defp record_pass(run, file, key, entry, env) do
    Gatehouse.Tests.Store.record_environment(run.store, Path.relative_to(file, run.root), env)

    if MapSet.equal?(entry.parts, entry.passed_parts),
      do: Gatehouse.Tests.Store.record(run.store, key),
      else: record_parts(run.store, key, entry)
  end

  defp record_parts(store, key, entry) do
    for part <- entry.passed_parts, do: Gatehouse.Tests.Store.record(store, "#{key}.#{part}")

    if Enum.all?(entry.parts, &Gatehouse.Tests.Store.passed?(store, "#{key}.#{&1}")),
      do: Gatehouse.Tests.Store.record(store, key)
  end
end
