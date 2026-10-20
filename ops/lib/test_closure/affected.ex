if !Code.ensure_loaded?(Ops.TestClosure), do: Code.require_file("../test_closure.ex", __DIR__)

defmodule Ops.TestClosure.Affected do
  @moduledoc """
  The selection behind `mix test.affected` (`testing/FR-002`, `testing/FR-003`)
  and `mix test.lanes --full` (`testing/FR-004`). The lanes themselves are the
  umbrella `mix.exs`'s.

  With `--since REF`: every test file whose closure holds a file changed
  between `REF` and the working tree. Without: every test file whose key has
  no recorded pass or whole-file skip, and the `machine_global` files whose closure changed since
  the upstream base, since those are never recorded.
  """

  alias Ops.TestClosure
  alias Ops.TestClosure.Store

  @switches [since: :string, explain: :boolean, dry_run: :boolean, prune: :boolean]
  @prune_days 30

  @doc """
  `:none`, or `{:run, selection}` with the selected `tests`, the
  `machine_global` ones among them and the `run` file the recorder reads.
  """
  def select(root, args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)
    store = Store.default(root)

    if opts[:prune] do
      steady = Path.join(Path.dirname(store), "axonn-test-steady")
      Mix.shell().info("Pruned #{Store.prune(store, @prune_days)} recorded passes")
      Mix.shell().info("Pruned #{Store.prune(steady, @prune_days)} recorded steady files")

      Mix.shell().info(
        "Pruned #{Store.prune(Store.skipped_dir(store), @prune_days)} recorded skips"
      )
    end

    if args == ["--prune"], do: :none, else: select(root, store, opts)
  end

  defp select(root, store, opts) do
    graph = TestClosure.build(root, cache: cache(store))
    chosen = choose(graph, store, opts)
    tests = Enum.map(chosen, &elem(&1, 0))

    Mix.shell().info("#{length(tests)} of #{length(graph.tests)} test files selected")

    if opts[:explain] || opts[:dry_run] do
      Enum.each(chosen, fn {test, cause} ->
        Mix.shell().info(if opts[:explain], do: "  #{test}  <- #{cause}", else: "  #{test}")
      end)
    end

    if opts[:dry_run] || tests == [], do: :none, else: {:run, selection(graph, store, tests)}
  end

  @doc "Every test file, with the recorder on: the full run's selection."
  def full(root) do
    store = Store.default(root)
    graph = TestClosure.build(root, cache: cache(store))
    selection(graph, store, graph.tests)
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
        {machine_global, plain} =
          Enum.split_with(graph.tests, &TestClosure.machine_global?(graph, &1))

        skipped =
          for {test, key} <- TestClosure.keys_in(graph, plain),
              Store.skipped?(store, key),
              into: MapSet.new(),
              do: test

        unpassed =
          graph
          |> TestClosure.unpassed_in(store, Enum.reject(plain, &MapSet.member?(skipped, &1)))
          |> Enum.map(&{&1, "no recorded pass"})

        changed =
          case base(graph.root) do
            nil -> []
            base -> since(graph, base)
          end

        machine_global = MapSet.new(machine_global)
        Enum.sort(unpassed ++ Enum.filter(changed, &MapSet.member?(machine_global, elem(&1, 0))))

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

  defp base(root) do
    Enum.find_value(["@{upstream}", "origin/main", "main"], fn ref ->
      case System.cmd("git", ["merge-base", "HEAD", ref], cd: root, stderr_to_stdout: true) do
        {sha, 0} -> String.trim(sha)
        _ -> nil
      end
    end)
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
