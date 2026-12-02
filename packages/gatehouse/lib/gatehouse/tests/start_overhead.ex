defmodule Gatehouse.Tests.StartOverhead do
  @moduledoc """
  What one test item pays before its first test (`testing/FR-1332`): the
  lane's wall time less the ExUnit time its log printed. It is recorded
  under the item's directory, printed for every item of a step, and read
  back as the floor under which items of a directory merge
  (`testing/FR-1331`). Only reads and records: it fails no gate.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.{Settings, Store}

  @small_ms 10_000
  @factor 10
  @least_ms 10_000
  @most_ms 60_000

  @finished ~r/^Finished in ([\d.]+) seconds?/m
  @mark ~r/^lagrange_test_kit phase (helper|database|ready) (\d+)$/m
  @phases [:start, :database, :helper, :load, :unsplit]

  @doc "The ExUnit time `log` printed, in ms, or nil when it printed none."
  @spec exunit_ms(Path.t()) :: non_neg_integer() | nil
  def exunit_ms(log) do
    with {:ok, text} <- File.read(log),
         [_ | _] = found <- Regex.scan(@finished, text),
         {seconds, _} <- found |> List.last() |> Enum.at(1) |> Float.parse() do
      round(seconds * 1000)
    else
      _none -> nil
    end
  end

  @doc """
  Records and prints the start overhead of each item, `%{name:, dir:,
  wall_ms:, log:}`, with its phases (`phases/2`, `testing/FR-1564`) under
  the `:boot_phase` tier as `"<dir> <phase>"`. An item whose log printed no
  ExUnit time has none. Returns the printed lines, the last each phase's
  sum over the items.
  """
  @spec finish(Path.t(), [map()]) :: [String.t()]
  def finish(store, items) do
    rows =
      for %{name: name, dir: dir, wall_ms: wall, log: log} <- items,
          exunit = exunit_ms(log),
          overhead = max(wall - exunit, 0),
          do: %{
            name: name,
            dir: dir,
            exunit_ms: exunit,
            overhead_ms: overhead,
            phases: phases(log, overhead)
          }

    for row <- rows do
      Store.record_duration(store, row.dir, :boot, row.overhead_ms)

      for {phase, ms} <- row.phases,
          do: Store.record_duration(store, "#{row.dir} #{phase}", :boot_phase, ms)
    end

    small =
      case Enum.count(rows, &(&1.exunit_ms < @small_ms)) do
        0 -> []
        small -> ["  #{small} items under 10 s"]
      end

    lines =
      Enum.map(rows, &"  #{&1.name}: start overhead #{seconds(&1.overhead_ms)} s#{split(&1)}") ++
        small ++ phase_sums(rows)

    Enum.each(lines, &Mix.shell().info(&1))
    lines
  end

  @doc """
  An item's `overhead` ms in the phases the marks of `LagrangeTestKit.start/1`
  in `log` split it into: `start` (to the helper), `database`, `helper` and
  `load` (to the first test); `[unsplit: overhead]` without all three marks.
  """
  @spec phases(Path.t(), non_neg_integer()) :: [{atom(), non_neg_integer()}]
  def phases(log, overhead) do
    marks =
      case File.read(log) do
        {:ok, text} ->
          Map.new(Regex.scan(@mark, text), fn [_, mark, ms] -> {mark, String.to_integer(ms)} end)

        _none ->
          %{}
      end

    case marks do
      %{"helper" => helper, "database" => database, "ready" => ready} ->
        [
          start: helper,
          database: max(database - helper, 0),
          helper: max(ready - database, 0),
          load: max(overhead - Enum.max([helper, database, ready]), 0)
        ]

      _unmarked ->
        [unsplit: overhead]
    end
  end

  defp split(%{phases: [unsplit: _ms]}), do: ""

  defp split(%{phases: phases}),
    do:
      " (" <> Enum.map_join(phases, ", ", fn {phase, ms} -> "#{phase} #{seconds(ms)}" end) <> ")"

  defp phase_sums([]), do: []

  defp phase_sums(rows) do
    phases = Enum.flat_map(rows, & &1.phases)

    sums =
      for phase <- @phases,
          found = for({^phase, ms} <- phases, do: ms),
          found != [],
          do: "#{phase} #{seconds(Enum.sum(found))} s"

    ["  start overhead by phase: " <> Enum.join(sums, ", ")]
  end

  @doc """
  The floor of `testing/FR-1331` for `dir`, in ms: `merge_floor:` when set,
  else ten times the median of its last recorded overheads, at least 10 s
  and at most 60 s but never under twice that median (`testing/FR-1563`),
  else the `item_floor` seconds.
  """
  @spec floor_ms(Path.t(), String.t(), %Settings{}) :: non_neg_integer()
  def floor_ms(store, dir, %Settings{} = settings) do
    case {settings.merge_floor, Map.get(Store.durations(store, :boot), dir)} do
      {seconds, _median} when is_number(seconds) -> round(seconds * 1000)
      {nil, nil} -> settings.item_floor[:seconds] * 1000
      {nil, median} -> (median * @factor) |> max(@least_ms) |> min(@most_ms) |> max(2 * median)
    end
  end

  @doc "Each directory's median recorded start overhead in ms (`testing/FR-1563`)."
  @spec overheads(Path.t()) :: %{String.t() => non_neg_integer()}
  def overheads(store), do: Store.durations(store, :boot)

  defp seconds(ms), do: Float.round(ms / 1000, 1)
end
