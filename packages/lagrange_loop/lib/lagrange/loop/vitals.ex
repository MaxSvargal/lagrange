defmodule Lagrange.Loop.Vitals do
  @moduledoc """
  The loop's autonomy vitals with their targets (`coding-loop/FR-887`): hand
  acts, stalled run hours by cause class, the share closed by the loop and
  the minutes to recover, per repository and in total; and the watch's
  `vitals` ledger entry of each window (`coding-loop/FR-2039`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Gatehouse.HeavyRun.Seat
  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.{Event, Hold, Item}

  @hand ["person", "orchestrator"]
  @recoveries [
    overload_recover_min: ["oom_killed"],
    diverged_recover_min: ["diverged"],
    death_recover_min: ["crashed", "orphaned"]
  ]
  @recovered ["task_started", "watch_started"]
  @classes [
    {"host load", ~r/load|overload|oom|memory|slot|admission|disk/i},
    {"gate fault", ~r/gate|precommit|prepush|red\b|check failed/i},
    {"git/base sync", ~r/base|conflict|diverge|merge|rebase|unpushed|checkout lag/i},
    {"claim", ~r/claim|lease|lock/i},
    {"ask/answer path", ~r/answer|\bask\b|decid|approval|which|should/i},
    {"token/session limit", ~r/token|session limit|rate limit|usage limit|context/i},
    {"spec gap", ~r/spec|requirement|scenario|contract/i},
    {"supervisor/process death", ~r/crash|orphan|died|killed|reaped|process death/i}
  ]

  @doc "The vitals per repository, then one `total` map, over the last `days` days up to `now`."
  @spec report(keyword(), pos_integer(), DateTime.t()) :: [map()]
  def report(targets, days, now) do
    from = DateTime.add(now, -days * 86_400)
    events = Ash.read!(Ash.Query.sort(Event, inserted_at: :asc, seq: :asc))
    items = Ash.read!(Item)
    holds = Ash.read!(Hold)

    roots =
      (Enum.map(events, & &1.repo_root) ++
         Enum.map(items, & &1.repo_root) ++ Enum.map(holds, & &1.repo_root))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.sort()

    per = fn root -> {Path.basename(root), &(&1.repo_root == root)} end

    figures =
      for r <- roots,
          {name, keep} = per.(r),
          do: figures(name, events, items, holds, keep, targets, days, from, now)

    figures ++
      [figures("total", events, items, holds, fn _ -> true end, targets, days, from, now)]
  end

  defp figures(name, events, items, holds, keep, targets, days, from, now) do
    events = Enum.filter(events, keep)
    items = Enum.filter(items, keep)
    holds = Enum.filter(holds, keep)

    acts =
      for e <- events,
          e.kind == "act",
          e.data["actor"] in [nil | ["person", "orchestrator"]],
          DateTime.compare(e.inserted_at, from) != :lt,
          do: e.inserted_at

    gaps =
      acts |> Enum.chunk_every(2, 1, :discard) |> Enum.map(fn [a, b] -> DateTime.diff(b, a) end)

    current = if acts == [], do: nil, else: DateTime.diff(now, List.last(acts))
    longest = (gaps ++ List.wrap(current)) |> Enum.max(fn -> nil end)

    closed =
      Enum.filter(
        items,
        &((&1.kind == "question" and &1.closed_at) && DateTime.compare(&1.closed_at, from) != :lt)
      )

    lifted = Enum.filter(holds, &(&1.lifted_at && DateTime.compare(&1.lifted_at, from) != :lt))

    stalled =
      items
      |> Enum.group_by(&class(&1.reason), &overlap(&1, from, now))
      |> Map.new(fn {class, secs} -> {class, hours(Enum.sum(secs))} end)
      |> Map.reject(fn {_, h} -> h == 0.0 end)

    fig =
      %{
        "hand_acts_per_day" => Float.round(length(acts) / days, 1),
        "longest_without_hand_h" => longest && hours(longest),
        "current_without_hand_h" => current && hours(current),
        "stalled_run_h" => stalled,
        "stalled_run_h_per_day" => Float.round(Enum.sum(Map.values(stalled)) / days, 1),
        "asks_closed_by_loop" => share(closed, &is_nil(&1.decided_surface)),
        "holds_lifted_by_loop" => share(lifted, &(&1.lifted_by not in @hand))
      }
      |> Map.merge(
        Map.new(@recoveries, fn {key, kinds} -> {Atom.to_string(key), recover(events, kinds)} end)
      )

    t = target_map(targets)
    Map.merge(fig, %{"repo" => name, "targets" => t, "missed" => missed(fig, t)})
  end

  defp class(reason) do
    Enum.find_value(@classes, "other", fn {name, re} -> if reason =~ re, do: name end)
  end

  defp overlap(item, from, now) do
    start = Enum.max([item.inserted_at, from], DateTime)
    stop = Enum.min([item.closed_at || now, now], DateTime)
    max(DateTime.diff(stop, start), 0)
  end

  defp hours(seconds), do: Float.round(seconds / 3600, 1)

  defp share([], _), do: nil
  defp share(rows, by_loop?), do: Float.round(Enum.count(rows, by_loop?) / length(rows), 2)

  defp recover(events, kinds) do
    minutes =
      for {e, i} <- Enum.with_index(events),
          e.kind in kinds,
          back = Enum.find(Enum.drop(events, i + 1), &(&1.kind in @recovered)),
          do: DateTime.diff(back.inserted_at, e.inserted_at) / 60

    case Enum.sort(minutes) do
      [] -> nil
      sorted -> Float.round(Enum.at(sorted, div(length(sorted), 2)) * 1.0, 1)
    end
  end

  defp target_map(targets) do
    %{
      "hand_acts_per_day" => targets[:hand_acts_per_day],
      "longest_without_hand_h" => targets[:longest_without_hand_h],
      "stalled_run_h_per_day" => targets[:stalled_run_h_per_day],
      "asks_closed_by_loop" => targets[:loop_closed_share],
      "holds_lifted_by_loop" => targets[:loop_closed_share],
      "overload_recover_min" => targets[:overload_recover_min],
      "diverged_recover_min" => targets[:diverged_recover_min],
      "death_recover_min" => targets[:death_recover_min]
    }
  end

  @minimums ["asks_closed_by_loop", "holds_lifted_by_loop"]

  defp missed(fig, targets) do
    for {key, target} <- targets,
        value = fig[key],
        target != nil,
        miss?(key, value, target),
        do: key
  end

  defp miss?(key, value, target) when key in @minimums, do: value < target
  defp miss?(_key, value, target), do: value > target

  @doc "The report as lines, one per repository and the total, with `!` after a missed figure."
  @spec lines([map()]) :: [String.t()]
  def lines(report), do: Enum.map(report, &line/1)

  defp line(r) do
    stalled =
      r["stalled_run_h"] |> Enum.sort() |> Enum.map_join(", ", fn {c, h} -> "#{c} #{h}" end)

    parts = [
      {"hand acts per day", r["hand_acts_per_day"], "hand_acts_per_day"},
      {"longest without hand", with_unit(r["longest_without_hand_h"], "h"),
       "longest_without_hand_h"},
      {"current without hand", with_unit(r["current_without_hand_h"], "h"), nil},
      {"stalled run h per day", r["stalled_run_h_per_day"], "stalled_run_h_per_day"},
      {"asks closed by loop", r["asks_closed_by_loop"], "asks_closed_by_loop"},
      {"holds lifted by loop", r["holds_lifted_by_loop"], "holds_lifted_by_loop"},
      {"overload recover", with_unit(r["overload_recover_min"], "min"), "overload_recover_min"},
      {"diverged recover", with_unit(r["diverged_recover_min"], "min"), "diverged_recover_min"},
      {"death recover", with_unit(r["death_recover_min"], "min"), "death_recover_min"}
    ]

    body =
      Enum.map_join(parts, "  ", fn {label, value, key} ->
        target = key && r["targets"][key]
        mark = if key in r["missed"], do: "!", else: ""
        "#{label} #{value || "-"}#{mark}" <> if(target, do: " (target #{target})", else: "")
      end)

    "#{r["repo"]}  #{body}" <> if(stalled == "", do: "", else: "  stalled by class: #{stalled}")
  end

  defp with_unit(nil, _), do: nil
  defp with_unit(v, unit), do: "#{v} #{unit}"

  @doc """
  The watch's vitals pass (`coding-loop/FR-2039`): the `vitals` entry of the
  window of `loop: [vitals: [minutes:]]` that holds `facts.now`, keyed
  `vitals:WINDOW_START`, written once. `facts`: `:now`, `:limit` (the lane
  cap), `:running` (the loops holding a lane after this tick's starts),
  `:decision` (the tick's start decision) and `:seams`: `:load` (`fn ->
  five-minute load end`), `:cpus`, `:seats` (`root -> seat report`),
  `:history` (`fn -> seat history rows end`), `:runs` and `:gate_status`.
  It calls no agent and no tool. Returns the entries written.
  """
  @spec record(Path.t(), keyword(), map()) :: [struct()]
  def record(root, config, facts) do
    minutes = get_in(config, [:vitals, :minutes]) || 60
    key = "vitals:" <> DateTime.to_iso8601(window(facts.now, minutes))

    if written?(root, key) do
      []
    else
      read = read(root, config, Map.put(facts, :minutes, minutes))
      %{text: text, data: data} = entry(read, nil)
      {:ok, written} = Orchestrator.append(root, "vitals", key, text, data: data, at: facts.now)
      [written]
    end
  end

  @doc "The watch's call of `record/3`, never raising into the tick."
  @spec watch(Path.t(), keyword(), map()) :: [struct()]
  def watch(root, config, facts) do
    record(root, config, facts)
  rescue
    error ->
      Logger.warning("vitals not written: " <> Exception.message(error))
      []
  end

  @doc """
  A `vitals` entry's text and data from the figures `read` holds, for the
  window or, with `wait`, for that wait past its median.
  """
  @spec entry(map(), map() | nil) :: %{text: String.t(), data: map()}
  def entry(read, nil) do
    text =
      "vitals #{read["window"]}: load #{read["load_per_core"] || "unread"}/core, " <>
        "#{read["free_seats"] || "?"} free seats, #{read["free_lanes"]} of #{read["lane_cap"]} lanes free, " <>
        "#{length(read["runnable"])} runnable, #{length(read["repeats"])} repeated shapes"

    %{text: String.slice(text, 0, 280), data: read}
  end

  defp window(now, minutes) do
    step = minutes * 60
    DateTime.from_unix!(div(DateTime.to_unix(now), step) * step)
  end

  defp written?(root, key),
    do: Orchestrator.list(root, kind: "vitals") |> Enum.any?(&(&1.key == key))

  defp read(root, _config, facts) do
    seams = facts[:seams] || []
    cpus = seams[:cpus] || Seat.cpus()
    load = (seams[:load] || fn -> Seat.loads().five end).()
    seats = (seams[:seats] || (&Seat.report/1)).(root)
    free_lanes = max(facts.limit - facts.running, 0)

    %{
      "window" => DateTime.to_iso8601(window(facts.now, facts[:minutes] || 60)),
      "at" => DateTime.to_iso8601(facts.now),
      "load" => load,
      "cpus" => cpus,
      "load_per_core" => load && Float.round(load / cpus, 2),
      "seats" => seats["heavy_seats"],
      "free_seats" => free_seats(seats),
      "lane_cap" => facts.limit,
      "running" => facts.running,
      "free_lanes" => free_lanes,
      "repeats" => repeats(root, facts.now),
      "runnable" =>
        Enum.take(Lagrange.Loop.Watch.startable(facts.decision)["changes"] || [], free_lanes)
    }
  end

  defp free_seats(%{"heavy_seats" => seats, "held" => held}) when is_integer(seats),
    do: max(seats - length(held), 0)

  defp free_seats(_report), do: nil

  defp repeats(root, now) do
    for shape <- Orchestrator.repeats(root, 7, now), shape.count > 1 do
      %{
        "command" => shape.command,
        "subject" => shape.subject,
        "class" => shape.class,
        "count" => shape.count
      }
    end
    |> Enum.take(5)
  end
end
