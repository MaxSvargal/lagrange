defmodule Gatehouse.Tests.Speed do
  @moduledoc """
  How long a suite's run took: each file over two seconds with no `slow:`
  reason and a whole run over the `wall N` row of `dir/test.ceiling`, read
  from the timing report a suite writes at its end. `dir/slow.baseline`
  names the files that count as having a reason. A file with a `median:`
  row and a tier with a `wall:` row of `dir/time.ceiling` have that row as
  their budget (`testing/FR-1102`, `Gatehouse.Tests.TimeCeiling`).
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.TimeCeiling

  @slow_ms 2_000
  @wall_margin 1.2
  @slowest 5

  @doc """
  A tier's recorded wall clock, in seconds. The default run's is the `wall`
  row of `dir/test.ceiling` (`testing/FR-014`), else `wall:default` of
  `dir/time.ceiling`; another tier's is its `wall:<tier>` row of
  `dir/time.ceiling`.
  """
  @spec budget(Path.t(), String.t()) :: {:ok, pos_integer()} | :error
  def budget(dir, tier \\ "default")

  def budget(dir, "default") do
    with :error <- Map.fetch(Gatehouse.Tests.SuiteChecks.ceilings(dir), "wall"),
         do: Map.fetch(TimeCeiling.rows(dir), "wall:default")
  end

  def budget(dir, tier), do: Map.fetch(TimeCeiling.rows(dir), "wall:" <> tier)

  @doc "A test file's budget in ms: its `median:` row of `dir/time.ceiling`, else two seconds."
  @spec file_budget(Path.t(), String.t()) :: pos_integer()
  def file_budget(dir, file), do: Map.get(TimeCeiling.medians(dir), file, @slow_ms)

  @doc """
  A timing report's findings, all reported and none failing: each file over
  its budget (its entry of `medians:`, `%{file => ms}`, else two seconds)
  with no `slow:` reason, and, unless `partial: true`, a run over `budget_s`
  by more than a fifth, naming its five slowest files.
  """
  @spec speed([%{file: String.t(), ms: number(), slow: String.t() | nil}], keyword()) ::
          [Gatehouse.Tests.SuiteChecks.finding()]
  def speed(rows, opts) do
    medians = Keyword.get(opts, :medians, %{})

    files =
      for %{file: file, ms: ms} = row <- rows,
          budget = Map.get(medians, file, @slow_ms),
          ms > budget,
          row[:slow] in [nil, ""],
          do: %{
            file: file,
            line: nil,
            report: true,
            detail:
              "#{file} took #{seconds(ms)} against a #{seconds(budget)} budget with no `slow:` reason"
          }

    budget = Keyword.fetch!(opts, :budget_s)
    wall = Keyword.fetch!(opts, :wall_s)

    run =
      if !opts[:partial] and wall > budget * @wall_margin do
        slowest =
          rows
          |> Enum.sort_by(& &1.ms, :desc)
          |> Enum.take(@slowest)
          |> Enum.map_join(", ", &"#{&1.file} (#{seconds(&1.ms)})")

        [
          %{
            file: nil,
            line: nil,
            report: true,
            detail: "the run took #{wall} s against a #{budget} s budget; slowest: #{slowest}"
          }
        ]
      else
        []
      end

    files ++ run
  end

  defp seconds(ms), do: :erlang.float_to_binary(ms / 1000, decimals: 1) <> " s"

  @doc """
  Reads the timing report `path` as `{rows, wall_s}`, keeping the suite's
  own test files: a test run from outside the suite is recorded by absolute path.
  """
  def report(path) do
    %{"files" => files, "wall_ms" => wall_ms} = JSON.decode!(File.read!(path))

    rows =
      for f <- files,
          Path.type(f["file"]) == :relative,
          do: %{file: f["file"], ms: f["ms"], slow: f["slow"]}

    {rows, wall_ms / 1000}
  end

  @doc """
  The post-suite check a suite's `test_helper.exs` runs: reads the timing
  report and prints the speed findings. Returns them.
  """
  def after_suite(dir, path, partial?, tier \\ "default") do
    with true <- File.exists?(path),
         {:ok, budget} <- budget(dir, tier) do
      {rows, wall} = report(path)
      known = slow_baseline(dir)
      rows = Enum.map(rows, &if(&1.file in known, do: %{&1 | slow: "slow.baseline"}, else: &1))

      findings =
        speed(rows,
          budget_s: budget,
          wall_s: Float.round(wall, 1),
          partial: partial?,
          medians: TimeCeiling.medians(dir)
        )

      if findings != [] do
        IO.puts(
          :stderr,
          "\nspeed:\n" <> Enum.map_join(findings, "\n", &("  " <> &1.detail))
        )
      end

      findings
    else
      _ -> []
    end
  end

  @doc """
  The files `dir/slow.baseline` names: measured over two seconds alone before
  their suite had a reason for each. The list only shrinks.
  """
  @spec slow_baseline(Path.t()) :: MapSet.t(String.t())
  def slow_baseline(dir) do
    case File.read(Path.join(dir, "slow.baseline")) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = line |> String.replace(~r/#.*/, "") |> String.trim(),
            line != "",
            into: MapSet.new(),
            do: line

      {:error, _none} ->
        MapSet.new()
    end
  end
end
