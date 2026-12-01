defmodule Gatehouse.Tests.MigrationReport do
  @moduledoc """
  What `mix gatehouse.migration_report` measures (`testing/FR-1623`): for each test file a diff
  changes, adds or removes, on the base tree and on the tip tree, its lines (git), tests, assertion
  lines (`Gatehouse.SourceRules.TestIntegrity.count/2`), seconds (the median of three runs), failed
  runs out of three (`Gatehouse.Tests.Load`, as `mix gatehouse.flake --repeat 3 --load 0`) and
  surviving mutants (`Gatehouse.Mutation`, where `mutation:` mutates the module).

  A file is named when its tip median is more than 5 percent above its base median (a file whose
  base median is under a second is judged in the total row only), when a tip run failed, or when
  more mutants survive on the tip. The table is written to `migration.report`, with the tip tree and
  the result, and `hash/1` is what a `Migration-Report:` trailer names.

  Seconds and test counts are read from the durations store the recorder fills
  (`Gatehouse.Tests.Store`): each of the three runs is a `Gatehouse.Tests.Load` run with
  `GATEHOUSE_TEST_PASSES` set to a run file of `Gatehouse.Tests.Affected.selection/3`, in a store
  of its own. The modules a file covers are its `Gatehouse.Tests.Closure` files that the
  `mutation:` `sources:` name, mutated only where the project has a `mutation:` section.

  `opts`: `base:` (required), `files:` (globs; default the `tests:` globs of `source_rules:`),
  `report:` (the path written, default `migration.report` under `root`), `runner:` (the
  `Gatehouse.Tests.Load` runner) and `mutation_runner:` (the `Gatehouse.Mutation` runner); the
  last two stand in for the real runs.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, Mutation}
  alias Gatehouse.SourceRules.TestIntegrity
  alias Gatehouse.Tests.{Affected, Closure, Load, Store}

  @threshold 1.05
  @judged_ms 1000
  @tests ["**/test/**/*_test.exs"]

  @type side :: %{
          lines: non_neg_integer(),
          tests: non_neg_integer(),
          assertions: non_neg_integer(),
          ms: non_neg_integer(),
          failed: non_neg_integer(),
          mutants: non_neg_integer() | nil
        }

  @doc "Measures and reports; `{:ok, report}` when no file is named, else `{:error, message, report}`."
  @spec run(Path.t(), keyword()) ::
          {:ok, map()} | {:error, String.t(), map()} | {:error, String.t()}
  def run(root, opts) do
    base = Keyword.fetch!(opts, :base)
    config = Config.section(:source_rules, root)

    with {:ok, changes} <- Base.changes(root, base) do
      paths = for {_kind, path} <- changes, test?(path, opts, config), do: path

      with_trees(root, base, fn dirs ->
        rows =
          for path <- paths,
              row = row(dirs, base, path, config, opts),
              do: row

        report(root, base, rows, opts)
      end)
    end
  end

  @doc "The hash of a report's text, trailing whitespace aside, 12 hex: what a `Migration-Report:` trailer names."
  @spec hash(String.t()) :: String.t()
  def hash(text),
    do:
      :sha256
      |> :crypto.hash(String.trim_trailing(text))
      |> Elixir.Base.encode16(case: :lower)
      |> binary_part(0, 12)

  defp test?(path, opts, config) do
    globs = opts[:files] || Keyword.get(config, :tests, @tests)
    Gatehouse.Glob.match?(List.wrap(globs), path)
  end

  defp row(dirs, base, path, config, opts) do
    before = side(Base.show(dirs.root, base, path), :base, path, config, dirs, opts)
    tip = side(File.read(Path.join(dirs.root, path)), :tip, path, config, dirs, opts)
    if before || tip, do: %{file: path, base: before, tip: tip}
  end

  defp side({:ok, text}, tree, path, config, dirs, opts) do
    run = measure(Map.fetch!(dirs, tree), dirs.root, path, opts)

    %{
      lines: text |> String.trim_trailing("\n") |> String.split("\n") |> length(),
      tests: run.tests,
      assertions: TestIntegrity.count(text, config),
      ms: median(run.ms),
      failed: run.failed,
      runs: length(run.ms),
      mutants: run.mutants
    }
  end

  defp side(_missing, _tree, _path, _config, _dirs, _opts), do: nil

  defp median([]), do: 0
  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))

  # The base tree is a worktree of the fork point; the tip is the checkout itself.
  defp with_trees(root, base, fun) do
    dir = Path.join(System.tmp_dir!(), "migration-base-#{System.unique_integer([:positive])}")
    {fork, 0} = System.cmd("git", ["merge-base", base, "HEAD"], cd: root)
    {_, 0} = System.cmd("git", ["worktree", "add", "--detach", dir, String.trim(fork)], cd: root)

    try do
      fun.(%{root: root, base: dir, tip: root})
    after
      System.cmd("git", ["worktree", "remove", "--force", dir], cd: root)
    end
  end

  # One file on one tree: three recorder-on runs, the seconds and the test count read from the
  # durations store after each, and the mutants of the modules the file covers.
  defp measure(dir, root, path, opts) do
    store = Path.join(System.tmp_dir!(), "migration-store-#{System.unique_integer([:positive])}")
    File.mkdir_p!(store)

    try do
      graph = Affected.graph(dir, store)
      run_file = Affected.selection(graph, store, [path]).run
      runner = if opts[:runner], do: [runner: opts[:runner]], else: []

      result =
        Load.run(
          Path.join(dir, path),
          [
            repeat: 3,
            load: 0,
            root: root,
            env: [{"GATEHOUSE_TEST_PASSES", run_file}],
            progress: fn
              {:run, _index, _seed, _run} ->
                send(self(), {:recorded, recorded_ms(store, path), recorded_tests(store, path)})

              _event ->
                :ok
            end
          ] ++ runner
        )

      taken = drain([])

      %{
        ms: for({ms, _tests} <- taken, is_integer(ms), do: ms),
        failed: Enum.count(result.runs, &Load.failed?/1),
        tests: taken |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 0 end),
        mutants: mutants(dir, graph, path, opts)
      }
    after
      File.rm_rf!(store)
    end
  end

  defp drain(taken) do
    receive do
      {:recorded, ms, tests} -> drain([{ms, tests} | taken])
    after
      0 -> Enum.reverse(taken)
    end
  end

  # The newest wall time of the file the recorder wrote, plain or machine-global.
  defp recorded_ms(store, path) do
    Enum.find_value([:plain, :machine_global], fn tier ->
      case Store.samples(store, tier)[path] do
        [ms | _] when is_integer(ms) -> ms
        _ -> nil
      end
    end)
  end

  defp recorded_tests(store, path),
    do: store |> Store.durations(:tests) |> Map.get(path, %{}) |> map_size()

  # The surviving mutants of the modules the file covers, where the project configures `mutation:`.
  defp mutants(dir, graph, path, opts) do
    with [_ | _] = section <- Config.section(:mutation, dir),
         sources = Keyword.get(section, :sources, Mutation.default_sources()),
         [_ | _] = files <-
           graph
           |> Closure.closure_in(path)
           |> Enum.filter(&Gatehouse.Glob.match?(sources, &1))
           |> Enum.sort() do
      runner = if opts[:mutation_runner], do: [runner: opts[:mutation_runner]], else: []

      dir
      |> Mutation.run(Enum.map(files, &{:file, &1}) ++ runner)
      |> Mutation.survivors()
      |> length()
    else
      _ -> nil
    end
  end

  defp report(root, base, rows, opts) do
    findings = Enum.flat_map(rows, &findings/1)
    total = total(rows)
    findings = findings ++ total_findings(total)
    green? = findings == []
    text = render(root, base, rows, total, green?)
    File.write!(Path.expand(opts[:report] || "migration.report", root), text)
    report = %{rows: rows, total: total, green?: green?, text: text, hash: hash(text)}

    if green?,
      do: {:ok, report},
      else: {:error, "migration report is red:\n" <> Enum.join(findings, "\n"), report}
  end

  defp findings(%{file: file, base: base, tip: tip}) do
    slower(file, base, tip) ++ flaky(file, tip) ++ weaker(file, base, tip)
  end

  defp slower(file, %{ms: before}, %{ms: now})
       when before >= @judged_ms and now > before * @threshold,
       do: ["#{file}: slower, median #{before} ms on the base and #{now} ms on the tip"]

  defp slower(_file, _base, _tip), do: []

  defp flaky(file, %{failed: failed, runs: runs}) when failed > 0,
    do: ["#{file}: failed #{failed} of #{runs} runs on the tip"]

  defp flaky(_file, _tip), do: []

  defp weaker(file, %{mutants: before}, %{mutants: now})
       when is_integer(before) and is_integer(now) and now > before,
       do: [
         "#{file}: #{now - before} more surviving #{if now - before == 1, do: "mutant", else: "mutants"} (#{before} on the base, #{now} on the tip)"
       ]

  defp weaker(_file, _base, _tip), do: []

  defp total(rows) do
    %{
      base: sum(for(%{base: side} when side != nil <- rows, do: side)),
      tip: sum(for(%{tip: side} when side != nil <- rows, do: side))
    }
  end

  defp sum(sides) do
    for key <- [:lines, :tests, :assertions, :ms, :failed], into: %{} do
      {key, sides |> Enum.map(&Map.fetch!(&1, key)) |> Enum.sum()}
    end
  end

  defp total_findings(%{base: %{ms: before}, tip: %{ms: now}})
       when before > 0 and now > before * @threshold,
       do: ["total: slower, #{before} ms on the base and #{now} ms on the tip"]

  defp total_findings(_total), do: []

  defp render(root, base, rows, total, green?) do
    {tree, 0} = System.cmd("git", ["rev-parse", "HEAD^{tree}"], cd: root)

    header = [
      "base: #{base}",
      "tip-tree: #{String.trim(tree)}",
      "result: #{if green?, do: "green", else: "red"}",
      "",
      "| file | lines | tests | assertions | median ms | failed runs | mutants |",
      "|---|---|---|---|---|---|---|"
    ]

    body =
      for %{file: file, base: before, tip: now} <- rows do
        cells(file, before, now)
      end

    (header ++
       body ++
       [
         "| total | #{pair(total, :lines)} | #{pair(total, :tests)} | #{pair(total, :assertions)} | #{pair(total, :ms)} | #{total.tip.failed} | |"
       ])
    |> Enum.join("\n")
    |> Kernel.<>("\n")
  end

  defp pair(%{base: before, tip: now}, key), do: "#{before[key]} -> #{now[key]}"

  defp cells(file, before, now) do
    field = fn key -> "#{get(before, key)} -> #{get(now, key)}" end

    "| #{file} | #{field.(:lines)} | #{field.(:tests)} | #{field.(:assertions)} | #{field.(:ms)} | #{get(now, :failed)} | #{field.(:mutants)} |"
  end

  defp get(nil, _key), do: "-"
  defp get(side, key), do: Map.get(side, key) || "-"
end
