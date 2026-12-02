defmodule Gatehouse.Memory do
  @moduledoc """
  Each gate step's peak memory against the `memory:` baseline
  (`verification/FR-905`): a step past double its baseline plus 100 MB
  runs once more alone and fails when it passes it again (`gates/FR-024`),
  and `mix gatehouse.memory --write` records the last run's peaks.
  A `unit:<kind>` row is the measured cost of one budget unit
  (`testing/FR-901`).
  """

  alias Gatehouse.{Bookkeeping, Capped, Config, Result}

  @slack_mb 100
  @last "_build/gatehouse/memory.last.tsv"

  @doc "The baseline path under `root`, or `nil` when `memory:` names none."
  def baseline(root \\ Config.root()), do: Config.section(:memory, root)[:baseline]

  @doc false
  @spec read(String.t()) :: %{String.t() => non_neg_integer()}
  def read(text) do
    for {_n, %{key: name, values: [mb]}} <- Bookkeeping.numbered(:baseline, text),
        {mb, ""} <- [Integer.parse(mb)],
        into: %{},
        do: {name, mb}
  end

  # Each row of the baseline `text` naming neither a `unit:` nor one of
  # `steps`, with its line number (`testing/FR-930`).
  @doc false
  @spec stale(String.t(), [String.t()]) :: [{pos_integer(), String.t()}]
  def stale(text, steps) do
    for {n, %{key: name}} <- Bookkeeping.numbered(:baseline, text),
        not held?(name, steps),
        do: {n, name}
  end

  # The baseline `text` with `last`'s peaks written in, its stale rows
  # dropped, and every kept row's owner and date kept.
  @doc false
  @spec rewrite(String.t(), %{String.t() => non_neg_integer()}, [String.t()]) :: String.t()
  def rewrite(text, last, steps) do
    {_gone, kept} = Bookkeeping.stale(:baseline, text, &held?(&1, steps))
    rows = Map.new(Bookkeeping.numbered(:baseline, kept))

    lines =
      for {line, n} <-
            kept |> String.trim_trailing("\n") |> String.split("\n") |> Enum.with_index(1) do
        case rows[n] do
          %{key: name} when is_map_key(last, name) ->
            Bookkeeping.put_count(:baseline, line, last[name])

          _ ->
            line
        end
      end

    known = MapSet.new(Map.values(rows), & &1.key)
    added = for {name, mb} <- Enum.sort(last), name not in known, do: "#{name}\t#{mb}"
    Enum.map_join(lines ++ added, "", &(&1 <> "\n"))
  end

  # The step names of every gate `config` declares.
  @doc false
  @spec steps(keyword()) :: [String.t()]
  def steps(config) do
    for gate <- [:precommit, :prepush],
        step <- Gatehouse.Gates.steps(gate, config),
        uniq: true,
        do: step.name
  end

  defp held?("unit:" <> _, _steps), do: true
  defp held?(name, steps), do: name in steps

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

  @doc """
  `result` against its `accepted` row with the run alone of `gates/FR-024`:
  `:within` when within its bound, `rerun` not called; over it, `rerun`
  runs the step once more with no other step running and answers
  `%{peak: bytes, load: load}`, or nil when it could not. `{:held, line}`
  when that second peak is over too or there is none, `{:load, line}` when
  it is within; the line names both peaks, the baseline and the loads.
  """
  @spec confirm(Result.t(), %{String.t() => non_neg_integer()}, (Result.t() -> map() | nil)) ::
          :within | {:held, String.t()} | {:load, String.t()}
  def confirm(%Result{} = result, accepted, rerun) do
    case over([result], accepted) do
      [] ->
        :within

      [line] ->
        first = "#{line}, at load #{load_text((result.stats || %{})["load_max"])}"

        case rerun.(result) do
          %{peak: peak, load: load} ->
            mb = Capped.mb(peak)
            both = "#{first}; run alone it peaked at #{mb} MB at load #{load_text(load)}"

            if mb > 2 * accepted[result.step.name] + @slack_mb,
              do: {:held, both},
              else: {:load, both <> ", within its bound: a load artefact"}

          nil ->
            {:held, first}
        end
    end
  end

  defp load_text(load) when is_number(load), do: Gatehouse.HeavyRun.Seat.number(load)
  defp load_text(_load), do: "unknown"

  @doc "Records the measured steps of `results` as the last run under `root`, keeping its `unit:` rows."
  def record(root, results) do
    units = for {"unit:" <> _ = name, mb} <- last(root), into: %{}, do: {name, mb}

    steps =
      for %Result{peak: peak, step: %{name: name}, status: status} <- results,
          peak > 0,
          status != :environment,
          into: %{},
          do: {name, Capped.mb(peak)}

    write_last(root, Map.merge(units, steps))
  end

  @doc "Records `bytes` as the last measured peak of one budget unit of `kind`."
  def record_unit(root, kind, bytes),
    do: write_last(root, Map.put(last(root), "unit:#{kind}", Capped.mb(bytes)))

  defp write_last(root, rows) do
    path = Path.join(root, @last)

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, render(rows)) do
      :ok
    else
      {:error, reason} ->
        Mix.shell().error("memory peaks not written: #{:file.format_error(reason)}")
    end
  end

  @doc "The last run's rows under `root`."
  def last(root \\ Config.root()) do
    case File.read(Path.join(root, @last)) do
      {:ok, text} -> read(text)
      {:error, _} -> %{}
    end
  end
end
