defmodule Gatehouse.Tests.Prediction do
  @moduledoc """
  Each lane's prediction checked against its run (`testing/FR-1244`, design
  D5). A finished lane writes a `:prediction` row for its directory beside
  the store: the prediction from its files, the prediction after scaling and
  its actual wall time, the last five kept. The directory's next prediction
  is its files' time scaled by the median of those rows' actual over files'
  prediction. A file with no recorded time counts its tests times the median
  per-test time of its directory, else of the store, else the
  `fallback_test_ms:` setting (`testing/FR-1606`). A lane whose actual time
  is more than the factor above or below its scaled prediction is named.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.{Affected, Store}

  @type row ::
          {base_ms :: non_neg_integer(), predicted_ms :: non_neg_integer(),
           actual_ms :: non_neg_integer()}

  @doc "Records a lane of directory `dir`: its files' prediction, its scaled prediction and its actual time."
  def record(store, dir, base_ms, predicted_ms, actual_ms, factor \\ :load),
    do: Store.record_duration(store, dir, :prediction, {base_ms, predicted_ms, actual_ms}, factor)

  @doc "`%{dir => [row]}`, each directory's last recorded lanes, newest first."
  @spec rows(Path.t()) :: %{String.t() => [row()]}
  def rows(store), do: Store.samples(store, :prediction)

  @doc """
  The ratio a directory's next prediction is scaled by: the median of its
  `rows`' actual over files' prediction, counting only rows whose files'
  prediction is at least `floor_ms` (`testing/FR-1303`), 1.0 with none.
  """
  def ratio(rows, floor_ms \\ 0) do
    rows
    |> Enum.flat_map(fn
      {base, _predicted, actual} when base > 0 and base >= floor_ms -> [actual / base]
      _other -> []
    end)
    |> median(1.0)
  end

  @doc "`ms` scaled by `ratio`."
  def scale(ms, ratio), do: round(ms * ratio)

  @doc """
  `ms` capped at `factor` times `slowest`, a file's largest recorded time or
  its directory's slowest file's (`testing/FR-1303`); `ms` when `slowest` is nil.
  """
  def bound(ms, nil, _factor), do: ms
  def bound(ms, slowest, factor), do: min(ms, round(slowest * factor))

  @doc """
  The per-test time a file with no row of directory `app_dir` counts: the
  median of the recorded tests of the files under it in `tests` (the store's
  `:tests` rows, by root-relative path), else of every recorded test, else
  `fallback_ms`, the `fallback_test_ms:` setting (`testing/FR-1606`). A test
  recorded under 1 ms counts as 1 ms (`testing/FR-1303`).
  """
  def per_test(tests, app_dir, fallback_ms) do
    times = fn rows -> for {_file, times} <- rows, {_name, ms} <- times, do: max(ms, 1) end
    own = tests |> Enum.filter(fn {file, _} -> Affected.in_dir?(file, app_dir) end) |> times.()

    case own do
      [] -> tests |> times.() |> median(fallback_ms)
      own -> median(own, fallback_ms)
    end
  end

  @doc """
  `durations` (`%{file => ms}`, by path under `app_root`) with each of
  `files` that has no entry at the sum of its own recorded test times, `own`
  (`%{file => ms}`), else at its test count times `per_test` (`testing/FR-1511`).
  """
  def fill(durations, files, app_root, per_test, own \\ %{}) do
    for file <- files, not is_map_key(durations, file), into: durations do
      {file, Map.get(own, file) || test_count(Path.join(app_root, file)) * per_test}
    end
  end

  @doc "The tests and properties a test file defines, read statically; at least one."
  def test_count(path) do
    case File.read(path) do
      {:ok, source} ->
        max(length(Regex.scan(~r/^\s*(test|property)\s+"/m, source)), 1)

      {:error, _} ->
        1
    end
  end

  @doc """
  One line for each of `lanes` (`%{name, predicted_ms, actual_ms, missing}`)
  whose actual time is more than `factor` above or below its prediction,
  with both times and the files that had no recorded time.
  """
  def misses(lanes, factor) do
    for %{predicted_ms: predicted, actual_ms: actual} = lane <- lanes,
        miss?(predicted, actual, factor) do
      without =
        case lane.missing do
          [] -> ""
          files -> "; no recorded time: " <> Enum.join(files, ", ")
        end

      "  prediction miss: #{lane.name}: predicted #{seconds(predicted)}, ran #{seconds(actual)}, " <>
        "past the factor of #{factor}#{without}"
    end
  end

  @doc "Whether `actual` is more than `factor` above or below `predicted`."
  def miss?(predicted, actual, factor),
    do: actual > predicted * factor or actual * factor < predicted

  @doc """
  For each directory with recorded lanes, `{dir, lanes, median ratio, share
  within factor}`: the ratio and the share against the scaled prediction,
  the one the lane printed.
  """
  def accuracy(store, factor) do
    for {dir, rows} <- Enum.sort(rows(store)), rows != [] do
      ratios = for {_base, predicted, actual} <- rows, predicted > 0, do: actual / predicted
      within = Enum.count(rows, fn {_base, p, a} -> not miss?(p, a, factor) end)
      {dir, length(rows), Float.round(median(ratios, 1.0) / 1, 2), within / length(rows)}
    end
  end

  defp seconds(ms) when ms >= 10_000, do: "#{div(ms, 1000)} s"
  defp seconds(ms), do: "#{Float.round(ms / 1000, 1)} s"

  defp median([], default), do: default

  defp median(values, _default) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end
end
