defmodule Gatehouse.Tests.SerialReport do
  @moduledoc """
  The serial work that bounds a run (`testing/FR-1245`): the recorded test
  modules ranked by the seconds each adds to a run's wall time. A module that
  does not run async counts its whole recorded time; an async one its time
  over the cases its lanes ran with, read from the file as
  `Gatehouse.Tests.Affected.async_weighted/4` reads it. Only reads: it
  changes no test and fails no gate.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.{Affected, Store}

  @step_rows 5
  @prepush_rows 10

  @type row :: %{
          file: String.t(),
          async?: boolean(),
          tests: non_neg_integer(),
          fixture?: boolean(),
          ms: non_neg_integer(),
          share: float()
        }

  @doc """
  The rows for the recorded files (all of them, or only `only`), longest
  first. `cases` is the `--max-cases` the lanes ran with.
  """
  @spec rows(Path.t(), Path.t(), pos_integer(), [String.t()] | nil) :: [row()]
  def rows(store, root, cases, only \\ nil) do
    plain = Store.durations(store, :plain)
    tests = Store.durations(store, :tests)

    files =
      for file <- Map.keys(plain),
          is_nil(only) or file in only,
          File.regular?(Path.join(root, file)),
          do: file

    weighted = Affected.async_weighted(plain, files, root, cases)

    rows =
      for file <- files do
        source = File.read!(Path.join(root, file))

        %{
          file: file,
          async?: async?(source),
          tests: tests |> Map.get(file, %{}) |> map_size(),
          fixture?: Regex.match?(~r/\bsetup_all\b/, source),
          ms: weighted[file],
          share: 0.0
        }
      end

    totals =
      Enum.group_by(rows, &Path.dirname(&1.file), & &1.ms)
      |> Map.new(fn {d, v} -> {d, Enum.sum(v)} end)

    rows
    |> Enum.map(&%{&1 | share: share(&1.ms, totals[Path.dirname(&1.file)])})
    |> Enum.sort_by(&{-&1.ms, &1.file})
  end

  defp async?(source), do: Regex.match?(~r/\basync:\s*true\b/, source)

  defp share(_ms, 0), do: 0.0
  defp share(ms, total), do: ms * 100 / total

  @doc "The report's lines: the sync share first, then one line a row."
  @spec lines([row()]) :: [String.t()]
  def lines([]), do: ["no module is recorded"]

  def lines(rows) do
    total = rows |> Enum.map(& &1.ms) |> Enum.sum()
    sync = for %{async?: false, ms: ms} <- rows, reduce: 0, do: (acc -> acc + ms)

    head = "sync share of serial seconds: #{seconds(sync)} of #{seconds(total)} s"
    [head | Enum.map(rows, &line/1)]
  end

  defp line(row) do
    [
      "#{seconds(row.ms)} s",
      if(row.async?, do: "async", else: "sync"),
      "#{row.tests} tests",
      if(row.fixture?, do: "shares a fixture", else: "no fixture"),
      "#{round(row.share)}% of #{Path.dirname(row.file)}",
      row.file
    ]
    |> Enum.join("  ")
  end

  @doc """
  Prints, at the end of a test step of `gate`, the `step_rows/1` rows that
  bounded it most for the `files` it ran, and records `cases` for the report.
  `:ok` always.
  """
  @spec print_step([String.t()], Path.t(), Path.t(), pos_integer(), String.t() | nil) :: :ok
  def print_step(files, root, store, cases, gate \\ nil) do
    Store.record_duration(store, "max-cases", :max_cases, cases)

    case rows(store, root, cases, files) do
      [] ->
        :ok

      rows ->
        Mix.shell().info("serial work that bounded the step:")

        rows
        |> Enum.take(step_rows(gate))
        |> Enum.each(&Mix.shell().info("  " <> line(&1)))
    end

    :ok
  end

  @doc "How many rows a test step of `gate` prints: ten in a prepush, five otherwise (`testing/FR-1291`)."
  @spec step_rows(String.t() | nil) :: pos_integer()
  def step_rows("prepush"), do: @prepush_rows
  def step_rows(_gate), do: @step_rows

  @doc "The `--max-cases` the last step recorded, else `default`."
  @spec recorded_cases(Path.t(), pos_integer()) :: pos_integer()
  def recorded_cases(store, default),
    do: Map.get(Store.durations(store, :max_cases), "max-cases", default)

  defp seconds(ms), do: round(ms / 1000)
end
