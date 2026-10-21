if !Code.ensure_loaded?(Ops.TestClosure), do: Code.require_file("../test_closure.ex", __DIR__)

if !Code.ensure_loaded?(Ops.ProductTests),
  do: Code.require_file("../product_tests.ex", __DIR__)

defmodule Ops.TestClosure.Affected do
  @moduledoc """
  The selection behind `mix test.affected` (`testing/FR-002`, `testing/FR-003`)
  and `mix test.lanes --full` (`testing/FR-004`). The lanes themselves are the
  umbrella `mix.exs`'s.

  With `--since REF`: every test file whose closure holds a file changed
  between `REF` and the working tree. Without: every test file whose key has
  no recorded pass or whole-file skip.
  """

  alias Ops.TestClosure
  alias Ops.TestClosure.Store

  @switches [
    since: :string,
    explain: :boolean,
    dry_run: :boolean,
    prune: :boolean,
    part: :string
  ]
  @prune_days 30
  @snapshot {__MODULE__, :snapshot}

  @doc """
  `:none`, or `{:run, selection}` with the selected `tests`, the
  `machine_global` ones among them and the `run` file the recorder reads.
  `opts`: `graph:` the graph to select from (else `graph/2`), `store:` the
  pass store.
  """
  def select(root, args, opts \\ []) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)
    store = opts[:store] || Store.default(root)

    if flags[:prune] do
      steady = Path.join(Path.dirname(store), "axonn-test-steady")
      Mix.shell().info("Pruned #{Store.prune(store, @prune_days)} recorded passes")
      Mix.shell().info("Pruned #{Store.prune(steady, @prune_days)} recorded steady files")

      Mix.shell().info(
        "Pruned #{Store.prune(Store.skipped_dir(store), @prune_days)} recorded skips"
      )
    end

    if args == ["--prune"],
      do: :none,
      else: chosen(opts[:graph] || graph(root, store), store, flags)
  end

  defp chosen(graph, store, opts) do
    chosen = choose(graph, store, opts)

    chosen =
      case opts[:part] do
        nil ->
          chosen

        part when part in ["product", "platform"] ->
          kept =
            graph |> part(Enum.map(chosen, &elem(&1, 0)), String.to_atom(part)) |> MapSet.new()

          Enum.filter(chosen, &MapSet.member?(kept, elem(&1, 0)))

        part ->
          Mix.raise("--part is product or platform, got #{inspect(part)}")
      end

    tests = Enum.map(chosen, &elem(&1, 0))

    Mix.shell().info("#{length(tests)} of #{length(graph.tests)} test files selected")

    if opts[:explain] || opts[:dry_run] do
      Enum.each(chosen, fn {test, cause} ->
        Mix.shell().info(if opts[:explain], do: "  #{test}  <- #{cause}", else: "  #{test}")
      end)
    end

    if opts[:dry_run] || tests == [], do: :none, else: {:run, selection(graph, store, tests)}
  end

  @doc """
  `tests` of `graph` in prepush's `part` (`testing/FR-072`): `:product` those
  of a product app that do not share the machine, which `product_repeat`
  repeats; `:platform` every other.
  """
  def part(graph, tests, :product), do: Enum.filter(tests, &product?(graph, &1))
  def part(graph, tests, :platform), do: Enum.reject(tests, &product?(graph, &1))

  defp product?(graph, test) do
    TestClosure.app_dir(test) in Ops.ProductTests.apps() and
      not TestClosure.shares_the_machine?(graph, test)
  end

  @doc """
  `[{lane, files}]`: each base lane's selected files, relative to its app.
  The machine-global lane takes only `selection.machine_global`, and no lane
  takes a file in `held`, which its tier lane runs (`testing/FR-074`).
  """
  def lane_files(lanes, selection, held) do
    for {name, app_dir, _args, _env} <- lanes do
      files =
        for test <- selection.tests,
            String.starts_with?(test, app_dir <> "/"),
            not is_map_key(held, test),
            name != "axonn-machine-global" or MapSet.member?(selection.machine_global, test),
            do: Path.relative_to(test, app_dir)

      {name, files}
    end
  end

  @doc "The key a lane's wall time is recorded under: its app and the test files its `args` name."
  def lane_key(app_dir, args) do
    files = args |> Enum.filter(&String.ends_with?(&1, ".exs")) |> Enum.sort()
    digest = :crypto.hash(:sha256, Enum.intersperse([app_dir | files], 0))
    "lane:" <> Base.encode16(digest, case: :lower)
  end

  @doc """
  The lanes of `predicted`, `[{ms, lane}]`, longest first, each at its wall
  time in `recorded` (`%{lane_key => ms}`) when its file set ran before.
  """
  def longest_first(predicted, recorded) do
    predicted
    |> Enum.sort_by(fn {ms, {_name, app_dir, args, _env}} ->
      -Map.get(recorded, lane_key(app_dir, args), ms)
    end)
    |> Enum.map(&elem(&1, 1))
  end

  @doc "Every test file, with the recorder on: the full run's selection."
  def full(root) do
    store = Store.default(root)
    graph = graph(root, store)
    selection(graph, store, graph.tests)
  end

  @doc """
  The graph of `root` built now, kept as the one `graph/2` returns for `root`
  in this VM: every step of a prepush selects and records under the keys of
  the tree it started on (`testing/FR-073`).
  """
  def snapshot(root, store, opts \\ []) do
    graph = TestClosure.build(Path.expand(root), Keyword.put_new(opts, :cache, cache(store)))
    :persistent_term.put(@snapshot, graph)
    graph
  end

  @doc "The kept snapshot of `root`, else its graph built now."
  def graph(root, store) do
    root = Path.expand(root)

    case :persistent_term.get(@snapshot, nil) do
      %TestClosure.Graph{root: ^root} = graph -> graph
      _ -> TestClosure.build(root, cache: cache(store))
    end
  end

  @doc """
  The tests whose pass was recorded in `store` under `graph`'s key at or
  after `since` (POSIX seconds) and whose key has moved since; their passes
  are dropped.
  """
  def moved(graph, store, since, opts \\ []) do
    recorded =
      for {test, key} <- TestClosure.keys_in(graph, graph.tests),
          {:ok, %File.Stat{mtime: mtime}} <- [File.stat(Path.join(store, key), time: :posix)],
          mtime >= since,
          do: {test, key}

    now = TestClosure.build(graph.root, Keyword.put_new(opts, :cache, cache(store)))
    present = MapSet.new(now.tests)
    current = TestClosure.keys_in(now, for({test, _} <- recorded, test in present, do: test))

    moved = for {test, key} <- recorded, current[test] != key, do: {test, key}
    Enum.each(moved, fn {_test, key} -> File.rm(Path.join(store, key)) end)
    moved |> Enum.map(&elem(&1, 0)) |> Enum.sort()
  end

  @doc "The closure misses the recorder wrote during a run."
  def misses(%{run: run}) do
    %{misses: dir} = run |> File.read!() |> :erlang.binary_to_term()

    case File.ls(dir) do
      {:ok, files} ->
        files
        |> Enum.flat_map(&(dir |> Path.join(&1) |> File.read!() |> String.split()))
        |> Enum.uniq()

      {:error, _} ->
        []
    end
  end

  defp choose(graph, store, opts) do
    case opts[:since] do
      nil ->
        skipped =
          for {test, key} <- TestClosure.keys_in(graph, graph.tests),
              Store.skipped?(store, key),
              into: MapSet.new(),
              do: test

        graph
        |> TestClosure.unpassed_in(store, Enum.reject(graph.tests, &MapSet.member?(skipped, &1)))
        |> Enum.map(&{&1, "no recorded pass"})

      ref ->
        since(graph, ref)
    end
  end

  defp since(graph, ref) do
    root = graph.root

    changed =
      git(root, ["diff", "--name-only", "--no-renames", ref]) ++
        git(root, ~w(ls-files --others --exclude-standard))

    removed =
      for path <- git(root, ["diff", "--name-only", "--no-renames", "--diff-filter=D", ref]),
          Path.extname(path) in [".ex", ".exs"],
          {source, 0} =
            System.cmd("git", ["show", "#{ref}:#{path}"], cd: root, stderr_to_stdout: true),
          modules = TestClosure.defined(source),
          modules != [],
          do: {path, modules}

    TestClosure.affected_in(graph, changed, removed: removed)
  end

  defp git(root, args) do
    {out, 0} = System.cmd("git", args, cd: root)
    String.split(out, "\n", trim: true)
  end

  @doc """
  `files` split into `count` lanes, `[{predicted_ms, files}]`, longest
  processing time first: each file, longest first, goes to the lane with the
  least predicted time. A file with no entry in `durations` counts as their
  median.
  """
  def balanced(files, durations, count) do
    median = median(Map.values(durations))

    files
    |> Enum.map(&{Map.get(durations, &1, median), &1})
    |> Enum.sort_by(fn {ms, file} -> {-ms, file} end)
    |> Enum.reduce(Map.new(1..count, &{&1, {0, []}}), fn {ms, file}, lanes ->
      {index, _} = Enum.min_by(lanes, fn {index, {total, _}} -> {total, index} end)
      Map.update!(lanes, index, fn {total, files} -> {total + ms, [file | files]} end)
    end)
    |> Enum.sort()
    |> Enum.map(fn {_index, {total, files}} -> {total, Enum.sort(files)} end)
  end

  @doc """
  `durations` with each async file in `files` (read under `root`) at its time
  over `cases`, the `--max-cases` its lane runs with.
  """
  def async_weighted(durations, files, root, cases) do
    for file <- files,
        ms = durations[file],
        Regex.match?(~r/\basync:\s*true\b/, File.read!(Path.join(root, file))),
        into: durations,
        do: {file, div(ms, cases)}
  end

  defp median([]), do: 1000

  defp median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end

  @doc "The scan cache beside `store`."
  def cache(store), do: Path.join(Path.dirname(store), "axonn-test-scans.etf")

  @doc "The selection of `tests` with the run file the recorder reads."
  def selection(graph, store, tests) do
    keys = TestClosure.keys_in(graph, tests)
    dir = Path.join(System.tmp_dir!(), "axonn-test-run-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    run = Path.join(dir, "run.etf")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: graph.root,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: Map.new(keys, fn {test, key} -> {Path.join(graph.root, test), key} end)
      })
    )

    %{
      tests: tests,
      machine_global:
        tests |> Enum.filter(&TestClosure.machine_global?(graph, &1)) |> MapSet.new(),
      run: run
    }
  end
end
