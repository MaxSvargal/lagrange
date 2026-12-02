defmodule Gatehouse.OpenSpec.Metrics.Slow do
  @moduledoc """
  The slowest test files of the reported week (`verification/FR-1150`):
  each file's runs are the samples of its durations-store row
  (`Gatehouse.Tests.Store`) when the row took its newest one inside the
  week, its budget is `Gatehouse.Tests.Speed.file_budget/2` of its suite.
  A file over its budget two weeks running, or in every run of a full
  week, gets a `slow` row in the lesson journal.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Lessons
  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.Tests.{Speed, Store}

  @rows 10
  @full_week 5

  @type file :: %{
          file: String.t(),
          samples: [non_neg_integer()],
          median: non_neg_integer(),
          budget: pos_integer(),
          runs: pos_integer(),
          total: non_neg_integer(),
          share: float(),
          exempt: boolean()
        }

  @doc "`%{path => [ms]}`, the plain-tier samples of each store row that took one inside `window`."
  @spec runs(Path.t(), Metrics.window()) :: %{String.t() => [non_neg_integer()]}
  def runs(store, window) do
    written = Store.written(store, :plain)

    for {path, samples} <- Store.samples(store, :plain),
        Metrics.within?(written[path], window),
        samples = Enum.filter(List.wrap(samples), &is_integer/1),
        samples != [],
        into: %{},
        do: {path, samples}
  end

  @doc """
  Each file of `runs` (paths from `root`) with its median, budget, number
  of runs, total and share of the week's test time, largest total first.
  A file its suite's `slow.baseline` names is `exempt`.
  """
  @spec files(Path.t(), %{String.t() => [non_neg_integer()]}) :: [file()]
  def files(root, runs) do
    week = runs |> Map.values() |> List.flatten() |> Enum.sum()

    runs
    |> Enum.map(fn {path, samples} ->
      {dir, file} = suite(root, path)
      total = Enum.sum(samples)

      %{
        file: path,
        samples: samples,
        median: median(samples),
        budget: Speed.file_budget(dir, file),
        runs: length(samples),
        total: total,
        share: if(week > 0, do: total / week, else: 0.0),
        exempt: MapSet.member?(Speed.slow_baseline(dir), file)
      }
    end)
    |> Enum.sort_by(&{-&1.total, &1.file})
  end

  @doc "The #{@rows} files of `files/2` with the largest total run time."
  @spec table([file()]) :: [file()]
  def table(files), do: Enum.take(files, @rows)

  @doc "The report's lines for the table of the checkout `name`."
  @spec lines(String.t(), [file()]) :: [String.t()]
  def lines(name, []), do: ["Slowest test files, #{name}: no test run recorded in the week"]

  def lines(name, rows) do
    [
      "Slowest test files, #{name}: total, median, budget, runs, share of the week"
      | for r <- rows do
          "  #{seconds(r.total)} s  median #{r.median} ms  budget #{r.budget} ms  " <>
            "#{r.runs} runs  #{round(r.share * 100)}%  #{r.file}"
        end
    ]
  end

  @doc "The table as JSON-ready maps."
  @spec json([file()]) :: [map()]
  def json(rows) do
    for r <- rows,
        do: %{
          "file" => r.file,
          "median" => r.median,
          "budget" => r.budget,
          "runs" => r.runs,
          "share" => Float.round(r.share / 1, 3)
        }
  end

  @doc "The paths of `files` whose median is over their budget, not exempt."
  @spec over([file()]) :: [String.t()]
  def over(files), do: for(f <- files, over?(f), do: f.file)

  @doc """
  The files of `files` that earn a `slow` journal row: over their budget
  this week and in `before`, the paths the previous week's report found
  over, or over in every run of a week with at least #{@full_week} runs.
  """
  @spec due([file()], MapSet.t(String.t())) :: [file()]
  def due(files, before) do
    for f <- files,
        over?(f),
        MapSet.member?(before, f.file) or
          (f.runs >= @full_week and Enum.all?(f.samples, &(&1 > f.budget))),
        do: f
  end

  @doc """
  Appends one `slow:<path>` row to the lesson journal of `root`
  (`Gatehouse.Lessons.note/5`) for each file `due/2` names, dated at the
  start of `window`, its cost the median's excess over the budget times
  the week's runs in minutes. A file whose journal already holds a `slow`
  row dated in `window` appends none. `dir:` as
  `Gatehouse.Lessons.journal/2`. Returns the paths appended.
  """
  @spec note(Path.t(), [file()], MapSet.t(String.t()), Metrics.window(), keyword()) ::
          [String.t()]
  def note(root, files, before, window, opts \\ []) do
    noted =
      for row <- Lessons.read(Lessons.journal(root, opts)),
          row.source == "slow",
          Metrics.within?(Metrics.at(%{"at" => row.date}), window),
          into: MapSet.new(),
          do: row.signature

    for f <- due(files, before), not MapSet.member?(noted, "slow:" <> f.file) do
      cost = max(ceil((f.median - f.budget) * f.runs / 60_000), 1)

      Lessons.note(
        root,
        "slow:" <> f.file,
        "slow",
        cost,
        Keyword.merge(opts, at: window.from, scrub: false)
      )

      f.file
    end
  end

  defp over?(f), do: not f.exempt and f.median > f.budget

  defp suite(root, path) do
    case String.split(path, "/test/", parts: 2) do
      [suite, rest] -> {Path.join(root, suite), "test/" <> rest}
      [_] -> {root, path}
    end
  end

  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))

  defp seconds(ms), do: Float.round(ms / 1000, 1)
end
