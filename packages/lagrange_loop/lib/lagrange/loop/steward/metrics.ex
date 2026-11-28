defmodule Lagrange.Loop.Steward.Metrics do
  @moduledoc """
  The steward's figures in `mix lagrange.loop metrics` (`coding-loop/FR-369`,
  design D9), from the rows of the verdict stream and the runs' `answered`
  events:

  - `asks`: the `ask` rows (`coding-loop/FR-362`) raised that UTC day;
  - `ask_age_median_hours` and `ask_age_max_hours`: the age, at the day's
    end, of the asks with no `closed` row of their run by then;
  - `red_idle_minutes`: the minutes a `red` or `lost` verdict stood (until a
    later green of its gate) while no run of the repository was running and
    no rerun of the reactor was queued, the idle window of
    `coding-loop/FR-356`. A run runs from its `started_at` to its verdict's
    `ended_at`, or until now when no verdict came; a rerun is queued from its
    `load` or `lost` `classified` row until the verdict of its rerun;
  - `untouched_share`: of the runs with a `closed` row that day, the share
    no person or orchestrator acted on. A stream row naming the run and
    `by`, `answered_by` or `acted_by` `person` or `orchestrator` touches it;
    so does an `answered` event of the run that no rule marked, beyond the
    answers the steward's own result rows account for. `nil` for a day with
    no closed run.

  Rows of another repository than the root's basename are not counted.
  """
  @moduledoc tier: :internal

  @people ["person", "orchestrator"]

  @doc """
  The figures of each day of `dates` (and a `"total"` map last) for the
  repository named `repo`, from stream `rows` and `answered` events
  (`%{run:, data:}`), as of `now`.
  """
  @spec days([Date.t()], String.t(), [map()], [map()], DateTime.t()) :: [map()]
  def days(dates, repo, rows, answered, now) do
    rows = Enum.filter(rows, &(&1["repo"] == repo))
    standing = standing(rows, now)
    busy = busy(rows, now)
    touched = touched(rows, answered)

    days =
      for d <- dates do
        from = DateTime.new!(d, ~T[00:00:00])
        to = Enum.min([DateTime.add(from, 86_400), now], DateTime)
        {median, max} = ages(rows, to)
        closed = closed_runs(rows, from, to)

        %{
          "asks" => Enum.count(rows, &(&1["row"] == "ask" and within?(&1["at"], from, to))),
          "ask_age_median_hours" => median,
          "ask_age_max_hours" => max,
          "red_idle_minutes" => idle_minutes(standing, busy, from, to),
          "untouched_share" => share(closed, touched),
          "closed_runs" => closed
        }
      end

    all = days |> Enum.flat_map(& &1["closed_runs"]) |> Enum.uniq()
    {median, max} = ages(rows, now)

    total = %{
      "asks" => days |> Enum.map(& &1["asks"]) |> Enum.sum(),
      "ask_age_median_hours" => median,
      "ask_age_max_hours" => max,
      "red_idle_minutes" => days |> Enum.map(& &1["red_idle_minutes"]) |> Enum.sum(),
      "untouched_share" => share(all, touched)
    }

    Enum.map(days, &Map.delete(&1, "closed_runs")) ++ [total]
  end

  defp ages(rows, at) do
    closed =
      for r <- rows, r["row"] == "closed", before?(r["at"], at), into: MapSet.new(), do: r["run"]

    hours =
      for r <- rows,
          r["row"] == "ask",
          before?(r["at"], at),
          not MapSet.member?(closed, r["run"]),
          do: Float.round(DateTime.diff(at, time(r["at"])) / 3600, 2)

    case Enum.sort(hours) do
      [] -> {nil, nil}
      sorted -> {median(sorted), List.last(sorted)}
    end
  end

  defp median(sorted) do
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid),
      else: Float.round((Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2, 2)
  end

  # Red and lost verdicts as windows from their end to the end of the next
  # green verdict of their gate, else now.
  defp standing(rows, now) do
    finished = Enum.filter(rows, &(&1["row"] == "verdict" and time(&1["ended_at"]) != nil))

    finished
    |> Enum.with_index()
    |> Enum.filter(fn {r, _} -> r["status"] in ["red", "lost"] end)
    |> Enum.map(fn {r, i} ->
      green =
        finished
        |> Enum.drop(i + 1)
        |> Enum.find(&(Lagrange.Loop.Verdicts.passed?(&1) and &1["gate"] == r["gate"]))

      {time(r["ended_at"]), if(green, do: time(green["ended_at"]), else: now)}
    end)
  end

  # Running runs and queued reruns, as windows.
  defp busy(rows, now) do
    verdicts = for r <- rows, r["row"] == "verdict", do: r
    ended = Map.new(verdicts, &{&1["run"], &1})
    reruns = for r <- verdicts, is_binary(r["rerun_of"]), into: %{}, do: {r["rerun_of"], r}

    running =
      for r <- rows,
          r["row"] in ["verdict", "started"],
          started = time(r["started_at"]),
          r["row"] == "verdict" or not Map.has_key?(ended, r["run"]),
          do: {started, end_of(r["row"] == "verdict" && r, now)}

    queued =
      for r <- rows,
          r["row"] == "classified",
          r["class"] in ["load", "lost"],
          at = time(r["at"]),
          do: {at, end_of(reruns[r["of"]], now)}

    running ++ queued
  end

  defp end_of(%{"ended_at" => at}, now), do: time(at) || now
  defp end_of(_, now), do: now

  defp idle_minutes(standing, busy, from, to) do
    seconds =
      standing
      |> clip(from, to)
      |> union()
      |> subtract(busy |> clip(from, to) |> union())
      |> Enum.map(fn {a, b} -> DateTime.diff(b, a) end)
      |> Enum.sum()

    div(seconds, 60)
  end

  defp clip(windows, from, to) do
    for {a, b} <- windows,
        a = Enum.max([a, from], DateTime),
        b = Enum.min([b, to], DateTime),
        DateTime.compare(a, b) == :lt,
        do: {a, b}
  end

  defp union(windows) do
    windows
    |> Enum.sort_by(&elem(&1, 0), DateTime)
    |> Enum.reduce([], fn
      {a, b}, [{pa, pb} | rest] when not is_nil(pa) ->
        if DateTime.compare(a, pb) != :gt,
          do: [{pa, Enum.max([b, pb], DateTime)} | rest],
          else: [{a, b}, {pa, pb} | rest]

      w, [] ->
        [w]
    end)
    |> Enum.reverse()
  end

  defp subtract(windows, cuts) do
    Enum.flat_map(windows, fn w ->
      Enum.reduce(cuts, [w], fn {ca, cb}, parts ->
        Enum.flat_map(parts, fn {a, b} ->
          left =
            if DateTime.compare(ca, a) == :gt, do: [{a, Enum.min([ca, b], DateTime)}], else: []

          right =
            if DateTime.compare(cb, b) == :lt, do: [{Enum.max([cb, a], DateTime), b}], else: []

          Enum.filter(left ++ right, fn {x, y} -> DateTime.compare(x, y) == :lt end)
        end)
      end)
    end)
  end

  defp closed_runs(rows, from, to),
    do: for(r <- rows, r["row"] == "closed", within?(r["at"], from, to), uniq: true, do: r["run"])

  defp share([], _touched), do: nil

  defp share(runs, touched),
    do: Float.round(Enum.count(runs, &(not MapSet.member?(touched, &1))) / length(runs), 2)

  # The runs a person or the orchestrator acted on.
  defp touched(rows, answered) do
    marked =
      for r <- rows,
          is_binary(r["run"]),
          Enum.any?(~w(by answered_by acted_by), &(r[&1] in @people)),
          do: r["run"]

    asks = for r <- rows, r["row"] == "ask", into: %{}, do: {r["id"], r["run"]}

    by_steward =
      Enum.frequencies(
        for r <- rows,
            r["row"] == "steward",
            r["phase"] == "result",
            r["action"] == "answer",
            String.starts_with?(to_string(r["what"]), "ok"),
            run = asks[r["trigger"]],
            do: run
      )

    unmarked =
      answered
      |> Enum.reject(&String.starts_with?(to_string(&1.data["answered_by"]), "rule:"))
      |> Enum.frequencies_by(& &1.run)

    answered_by_people =
      for {run, n} <- unmarked, n > Map.get(by_steward, run, 0), do: run

    MapSet.new(marked ++ answered_by_people)
  end

  defp within?(at, from, to) do
    case time(at) do
      nil -> false
      t -> DateTime.compare(t, from) != :lt and DateTime.compare(t, to) == :lt
    end
  end

  defp before?(at, to) do
    case time(at) do
      nil -> false
      t -> DateTime.compare(t, to) != :gt
    end
  end

  # A row's time, or nil when it holds none: a row with an empty or
  # malformed time is counted as one without that time.
  defp time(iso) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, t, _} -> t
      {:error, _} -> nil
    end
  end

  defp time(_), do: nil
end
