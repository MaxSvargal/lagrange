defmodule Gatehouse.Tests.Repeat do
  @moduledoc """
  The seed-repeat runs a push makes (`testing/FR-009`, `FR-015`, `FR-079`):
  each changed package's suite, and each changed test file of a product app,
  under several seeds side by side; a test whose outcome follows the seed
  fails the step.

  Options shared by both: `:ports` (endpoint port variables each run gets
  free values for), `:env` (added to each run and to the reruns that
  settle a differing test) and `:slots` (a pool of `Lanes.slot_pool/1` every
  compile and seed takes its slot from, in place of the node's registered one).
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.{Affected, Closure, Flake, Lanes, Store, SuiteChecks}

  @batch 100
  @deadline 30 * 60_000

  @doc """
  Repeats the suite of each of `dirs` (relative to `root`) that the work
  changed since HEAD left the base (`:base`, else `Gatehouse.Base.ref/1`),
  every one when the diff cannot be read; raises naming each test whose
  outcome follows the seed. Every compile and seed holds a slot of the
  lanes' budget (`testing/FR-903`). `:deadline` (#{div(@deadline, 60_000)}
  minutes by default) bounds each wait for a slot and each seed's run; past
  it the step fails, naming the package.
  """
  def packages(root, dirs, runs, opts \\ []) do
    table = Keyword.get_lazy(opts, :table, fn -> Lanes.table(root) end)
    deadline = Keyword.get(opts, :deadline, @deadline)
    pool = opts[:slots]

    changed =
      case changed_paths(root, opts) do
        {:ok, paths} -> changed_dirs(dirs, paths)
        {:error, _} -> dirs
      end

    reports =
      changed
      |> Task.async_stream(
        fn dir ->
          {:ok, empty} = Agent.start_link(fn -> [] end)

          try do
            results =
              SuiteChecks.seeded_runs(Path.join(root, dir), runs,
                side_by_side: true,
                progress: &note_empty(empty, &1),
                ports: Keyword.get(opts, :ports, []),
                env: Keyword.get(opts, :env, []),
                max_cases: Lanes.max_cases(table),
                slot: &Lanes.with_slot(table, &2, &1, deadline, pool),
                deadline: deadline,
                mix: Keyword.get(opts, :mix, "mix")
              )

            record_seeded(Path.join(root, dir), results, SuiteChecks.differing(results))
            package_reports(dir, runs, results, Agent.get(empty, &Enum.reverse/1))
          rescue
            error in Mix.Error -> ["  #{dir}: #{error.message}"]
          after
            Agent.stop(empty)
          end
        end,
        timeout: :infinity,
        max_concurrency: max(length(changed), 1)
      )
      |> Enum.flat_map(fn {:ok, lines} -> lines end)

    if reports == [],
      do: Mix.shell().info("package_repeat: #{length(changed)} changed packages steady"),
      else: Mix.raise("package_repeat failed:\n" <> Enum.join(reports, "\n"))
  end

  # The paths the work at `root` changed since HEAD left the base.
  defp changed_paths(root, opts) do
    base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)

    with {:ok, changes} <- Gatehouse.Base.changes(root, base),
         do: {:ok, Enum.map(changes, &elem(&1, 1))}
  end

  @doc "The members of `dirs` that some path in `paths` falls under."
  def changed_dirs(dirs, paths),
    do: Enum.filter(dirs, fn dir -> Enum.any?(paths, &String.starts_with?(&1, dir <> "/")) end)

  @doc """
  The report lines for one package's seeded `results` of `runs` seeds. Each
  seed that ran no tests is reported with its line from `empty` (its seed
  and the tail of its output) when one is given, so the report says why.
  """
  def package_reports(dir, runs, results, empty \\ []) do
    missing = runs - length(results)
    told = for line <- Enum.take(empty, missing), do: "  #{dir}: #{line}"

    List.duplicate("  #{dir}: a seed ran no tests", missing - length(told)) ++
      told ++
      for %{test: test, seed: seed} = report <- SuiteChecks.differing(results),
          do: "  #{dir}: #{test} fails with --seed #{seed}\n#{report.detail}"
  end

  # Keeps the progress line of a seed that ran no tests, which holds the tail of its output.
  defp note_empty(agent, line) do
    if String.contains?(line, " ran no tests "),
      do: Agent.update(agent, &[line | &1]),
      else: :ok
  end

  @doc """
  The changed `*_test.exs` files that exist under one of `apps`' `test/`,
  but those `ignore` (a regex: fixtures the suite keeps out) matches.
  """
  @spec selection([String.t()], Path.t(), [String.t()], Regex.t()) :: [String.t()]
  def selection(changed, root, apps, ignore) do
    for path <- Enum.sort(Enum.uniq(changed)),
        String.ends_with?(path, "_test.exs"),
        not Regex.match?(ignore, path),
        Enum.any?(apps, &String.starts_with?(path, &1 <> "/test/")),
        File.regular?(Path.join(root, path)),
        do: path
  end

  @doc """
  Repeats the product test files `selection/4` picks from the diff since
  HEAD left the base (`Gatehouse.Base.ref/1`), batch by batch; a file steady under every seed is recorded
  steady under its test-tree key and passing under its full key, so a lib
  edit reruns it once in `test.affected` and a test edit repeats it here.
  Files that share the machine are left to `test.affected`.

  Options besides the shared ones: `:apps`, `:ignore` (as in `selection/4`),
  `:batch` (files per run, default #{@batch}), `:base` and `:deadline` (as
  in `packages/4`), and `:prepare`, called as `prepare.(app, dir, files)`
  before an app's batches and returning extra env.
  """
  def product(root, runs, opts) do
    case changed_paths(root, opts) do
      {:ok, paths} -> product_on(root, runs, paths, opts)
      {:error, reason} -> Mix.raise("product_repeat: no diff against the base: #{reason}")
    end
  end

  defp product_on(root, runs, paths, opts) do
    passes = Store.default(root)
    steady = Store.beside(passes, "steady")
    graph = Affected.graph(root, passes)

    affected = selection(paths, root, Keyword.fetch!(opts, :apps), Keyword.fetch!(opts, :ignore))

    selected = Affected.part(graph, affected, :product)
    global = affected -- selected

    keys = %{
      pass: Closure.keys_in(graph, selected),
      steady: Closure.keys_in(graph, selected, &Closure.test_tree?/1)
    }

    due = Enum.reject(selected, &Store.passed?(steady, keys.steady[&1]))
    stores = %{steady: steady, passes: passes}

    reports =
      for {app, tests} <- Enum.group_by(due, &Closure.app_dir/1),
          report <- files(root, app, tests, runs, keys, stores, opts),
          do: report

    if reports == [],
      do:
        Mix.shell().info(
          "product_repeat: #{length(selected)} selected product tests steady, " <>
            "#{length(selected) - length(due)} already recorded, " <>
            "#{length(global)} machine-global left to test.affected"
        ),
      else:
        Mix.raise(
          "tests that fail under every seed or follow the seed, and batches no seed ran:\n" <>
            Enum.join(reports, "\n")
        )
  end

  defp files(root, app, tests, runs, keys, stores, opts) do
    dir = Path.join(root, app)
    files = Enum.map(tests, &Path.relative_to(&1, app))

    Mix.shell().info(
      "product_repeat: #{app}, #{length(files)} files x #{runs} seeds side by side"
    )

    batches = tests |> Enum.zip(files) |> Enum.chunk_every(Keyword.get(opts, :batch, @batch))
    prepare = Keyword.get(opts, :prepare, fn _app, _dir, _files -> [] end)
    env = Keyword.get(opts, :env, []) ++ prepare.(app, dir, files)
    table = Keyword.get_lazy(opts, :table, fn -> Lanes.table(root) end)
    deadline = Keyword.get(opts, :deadline, @deadline)
    pool = opts[:slots]

    try do
      SuiteChecks.compile!(
        dir,
        [{"MIX_ENV", "test"} | env],
        &Lanes.with_slot(table, &2, &1, deadline, pool)
      )
    rescue
      error in Mix.Error -> Mix.raise("product_repeat: #{app}: #{error.message}")
    end

    batches
    |> Enum.with_index(1)
    |> Enum.group_by(fn {_batch, index} -> rem(index - 1, 2) end)
    |> Enum.map(fn {lane, lane_batches} ->
      Task.async(fn ->
        for {batch, index} <- lane_batches,
            report <-
              batch(app, dir, batch, "#{index}/#{length(batches)}", runs, keys,
                stores: stores,
                env: env,
                settle_env: Keyword.get(opts, :env, []),
                ports: Keyword.get(opts, :ports, []),
                max_cases: Lanes.max_cases(table),
                slot: &Lanes.with_slot(table, &2, &1, deadline, pool),
                deadline: deadline,
                first_partition: lane * runs + 1
              ),
            do: report
      end)
    end)
    |> Task.await_many(:infinity)
    |> Enum.concat()
  end

  defp batch(app, dir, batch, label, runs, keys, opts) do
    files = Enum.map(batch, &elem(&1, 1))
    %{steady: steady, passes: passes} = opts[:stores]

    results =
      SuiteChecks.seeded_runs(dir, runs,
        files: files,
        side_by_side: true,
        compile: false,
        slot: opts[:slot],
        deadline: opts[:deadline],
        ports: opts[:ports],
        env: opts[:env],
        max_cases: opts[:max_cases],
        first_partition: opts[:first_partition],
        progress: &Mix.shell().info("product_repeat: #{app} batch #{label} " <> &1)
      )

    failed =
      for {_seed, failures} <- results, %{file: file} <- failures, into: MapSet.new(), do: file

    if length(results) == runs do
      for {test, file} <- batch, file not in failed do
        Store.record(steady, keys.steady[test])
        Store.record(passes, keys.pass[test])
      end
    end

    unstarted =
      if length(results) < runs,
        do: ["  #{app} batch #{label}: #{runs - length(results)} of #{runs} seeds ran no tests"],
        else: []

    always =
      for {seed, failures} <- Enum.take(results, 1),
          %{test: test} <- failures,
          Enum.all?(results, fn {_seed, other} -> Enum.any?(other, &(&1.test == test)) end),
          do: "  #{app}: #{test} fails under every seed, --seed #{seed} among them"

    %{seeded: seeded, load: load} = SuiteChecks.settle(dir, results, env: opts[:settle_env])
    record_seeded(dir, results, seeded)

    for entry <- load, do: Mix.shell().info(SuiteChecks.load_line(entry))

    reports =
      unstarted ++
        always ++
        for %{test: test, seed: seed} = differing <- seeded,
            do: "  #{app}: #{test} fails with --seed #{seed}#{starved(differing[:pool])}"

    if reports != [] do
      Mix.shell().info(
        "product_repeat: #{app} batch #{label} ran, from #{app}:\n  " <> Enum.join(files, "\n  ")
      )
    end

    reports
  end

  # One `seed_repeat` flake per test of the app at `dir` whose outcome
  # followed the seed, with the seeds it failed under and the seeds run
  # (`testing/FR-1083`, design D2); written before the step fails.
  defp record_seeded(_dir, _results, []), do: :ok

  defp record_seeded(dir, results, differing) do
    flakes =
      for %{test: test, file: file} <- differing, is_binary(file) do
        failed = Enum.count(results, fn {_seed, f} -> Enum.any?(f, &(&1.test == test)) end)
        name = String.replace(test, ~r/ \([\w.]+\)\z/, "")

        {Flake.key(dir, file, name), %{"seeds_failed" => failed, "seeds_run" => length(results)}}
      end

    Flake.record(dir, "seed_repeat", flakes)
  end

  defp starved(nil), do: ""
  defp starved(pool), do: " (#{pool})"
end
