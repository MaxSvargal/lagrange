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

  `opts`: `base:` (required), `files:` (globs; default the `tests:` globs of `source_rules:`),
  `measure:` (`fn :base | :tip, file -> %{ms: [3 integers], failed: n, tests: n}`), `mutants:`
  (`fn :base | :tip, file -> non_neg_integer() | nil`) and `report:` (the path written, default
  `migration.report` under `root`). The two functions stand in for the runs of a real check host.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config}
  alias Gatehouse.SourceRules.TestIntegrity
  alias Gatehouse.Tests.Load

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

      with_trees(root, base, opts, fn measure, mutants ->
        rows =
          for path <- paths,
              row = row(root, base, path, config, measure, mutants),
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

  defp row(root, base, path, config, measure, mutants) do
    before = side(Base.show(root, base, path), :base, path, config, measure, mutants)
    tip = side(File.read(Path.join(root, path)), :tip, path, config, measure, mutants)
    if before || tip, do: %{file: path, base: before, tip: tip}
  end

  defp side({:ok, text}, tree, path, config, measure, mutants) do
    run = measure.(tree, path)

    %{
      lines: text |> String.trim_trailing("\n") |> String.split("\n") |> length(),
      tests: run.tests,
      assertions: TestIntegrity.count(text, config),
      ms: median(run.ms),
      failed: run.failed,
      runs: length(run.ms),
      mutants: mutants.(tree, path)
    }
  end

  defp side(_missing, _tree, _path, _config, _measure, _mutants), do: nil

  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))

  # The measuring functions: the options', else the real runs, the base one in a worktree.
  defp with_trees(root, base, opts, fun) do
    if opts[:measure] do
      fun.(opts[:measure], Keyword.get(opts, :mutants, fn _tree, _file -> nil end))
    else
      with_base_tree(root, base, fn dir ->
        fun.(&measure(root, dir, &1, &2), Keyword.get(opts, :mutants, fn _tree, _file -> nil end))
      end)
    end
  end

  defp with_base_tree(root, base, fun) do
    dir = Path.join(System.tmp_dir!(), "migration-base-#{System.unique_integer([:positive])}")
    {fork, 0} = System.cmd("git", ["merge-base", base, "HEAD"], cd: root)
    {_, 0} = System.cmd("git", ["worktree", "add", "--detach", dir, String.trim(fork)], cd: root)

    try do
      fun.(dir)
    after
      System.cmd("git", ["worktree", "remove", "--force", dir], cd: root)
    end
  end

  defp measure(root, base_dir, tree, path) do
    dir = if tree == :base, do: base_dir, else: root
    {:ok, text} = File.read(Path.join(dir, path))
    clock = :counters.new(1, [])

    result =
      Load.run(Path.join(dir, path),
        repeat: 3,
        load: 0,
        root: root,
        progress: fn
          {:load, _pids} -> :counters.put(clock, 1, System.monotonic_time(:millisecond))
          {:run, _index, _seed, _run} -> :ok
        end
      )

    ms = for run <- result.runs, do: run_ms(run)
    %{ms: ms, failed: Enum.count(result.runs, &Load.failed?/1), tests: tests(text)}
  end

  defp run_ms(%{tail: tail}) do
    case Regex.run(~r/Finished in ([\d.]+) seconds/, tail) do
      [_, seconds] -> round(String.to_float(seconds) * 1000)
      nil -> 0
    end
  end

  defp tests(text), do: length(Regex.scan(~r/^\s*test\s+"/m, text))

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
