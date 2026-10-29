defmodule Gatehouse.Memory do
  @moduledoc """
  Each gate step's peak memory against the `memory:` baseline
  (`verification/FR-905`): a step past double its baseline plus 100 MB
  fails, and `mix gatehouse.memory --write` records the last run's peaks.
  A `unit:<kind>` row is the measured cost of one budget unit
  (`testing/FR-901`).
  """

  alias Gatehouse.{Capped, Config, Result}

  @slack_mb 100
  @last "_build/gatehouse/memory.last.tsv"

  @doc "The baseline path under `root`, or `nil` when `memory:` names none."
  def baseline(root \\ Config.root()), do: Config.section(:memory, root)[:baseline]

  @doc false
  @spec read(String.t()) :: %{String.t() => non_neg_integer()}
  def read(text) do
    for line <- String.split(text, "\n"),
        not String.starts_with?(line, "#"),
        [name, mb] <- [String.split(line, "\t")],
        {mb, ""} <- [Integer.parse(String.trim(mb))],
        into: %{},
        do: {name, mb}
  end

  @doc "`rows` as baseline text, sorted by name."
  def render(rows) do
    "# Peak MB per gate step (verification/FR-905); `mix gatehouse.memory --write` records it.\n" <>
      Enum.map_join(Enum.sort(rows), "", fn {name, mb} -> "#{name}\t#{mb}\n" end)
  end

  @doc "The baseline rows under `root`; `%{}` without one or when the config cannot be read."
  def accepted(root \\ Config.root()) do
    with path when is_binary(path) <- baseline(root),
         {:ok, text} <- File.read(Path.join(root, path)) do
      read(text)
    else
      _ -> %{}
    end
  rescue
    ArgumentError -> %{}
  end

  @doc "One line per measured step of `results` whose peak passes double its `accepted` row plus #{@slack_mb} MB."
  @spec over([Result.t()], %{String.t() => non_neg_integer()}) :: [String.t()]
  def over(results, accepted) do
    for %Result{peak: peak, step: %{name: name}} <- results,
        peak > 0,
        mb = Capped.mb(peak),
        base = accepted[name],
        base && mb > 2 * base + @slack_mb,
        do: "#{name} peaked at #{mb} MB against its baseline of #{base} MB"
  end

  @doc "Records the measured steps of `results` as the last run under `root`, keeping its `unit:` rows."
  def record(root, results) do
    units = for {"unit:" <> _ = name, mb} <- last(root), into: %{}, do: {name, mb}

    steps =
      for %Result{peak: peak, step: %{name: name}} <- results,
          peak > 0,
          into: %{},
          do: {name, Capped.mb(peak)}

    write_last(root, Map.merge(units, steps))
  end

  @doc "Records `bytes` as the last measured peak of one budget unit of `kind`."
  def record_unit(root, kind, bytes),
    do: write_last(root, Map.put(last(root), "unit:#{kind}", Capped.mb(bytes)))

  defp write_last(root, rows) do
    path = Path.join(root, @last)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, render(rows))
  end

  @doc "The baseline with the last run's rows in place of `accepted`'s, the rest kept."
  def merged(accepted, last), do: Map.merge(accepted, last)

  @doc "The last run's rows under `root`."
  def last(root \\ Config.root()) do
    case File.read(Path.join(root, @last)) do
      {:ok, text} -> read(text)
      {:error, _} -> %{}
    end
  end
end
