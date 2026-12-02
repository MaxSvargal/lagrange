defmodule Gatehouse.OpenSpec.Metrics.Slow do
  @moduledoc """
  The slowest test files of the reported week (`verification/FR-1150`):
  each file's runs are the samples of its durations-store row
  (`Gatehouse.Tests.Store`) when the row took its newest one inside the
  week, its budget is `Gatehouse.Tests.Speed.file_budget/2` of its suite.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.Tests.{Speed, Store}

  @rows 10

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

  defp suite(root, path) do
    case String.split(path, "/test/", parts: 2) do
      [suite, rest] -> {Path.join(root, suite), "test/" <> rest}
      [_] -> {root, path}
    end
  end

  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))

  defp seconds(ms), do: Float.round(ms / 1000, 1)
end
