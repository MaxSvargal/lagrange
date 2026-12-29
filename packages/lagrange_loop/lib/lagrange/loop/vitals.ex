defmodule Lagrange.Loop.Vitals do
  @moduledoc """
  The loop's autonomy vitals with their targets (`coding-loop/FR-887`): hand
  acts, stalled run hours by cause class, the share closed by the loop and
  the minutes to recover, per repository and in total; and the watch's
  `vitals` ledger entry of each window (`coding-loop/FR-2039`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Gatehouse.HeavyRun.Seat
  alias Lagrange.Loop.{GateWait, Inbox, Orchestrator}
  alias Lagrange.Loop.Store.{Event, Hold, Item, LedgerEntry, Loop}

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
  `:history` (`fn -> seat history rows end`), `:runs` (`root -> [%{run:,
  repo:, kind:, at:}]`, the recorded check-host runs) and `:gate_status`
  (`HostFaults.gate_status/2`). A wait past the 7-day median of its kind
  (design D4) gets its own entry, keyed `vitals:wait:SOURCE:RUN`, written
  once. It calls no agent and no tool. Returns the entries written.
  """
  @spec record(Path.t(), keyword(), map()) :: [struct()]
  def record(root, config, facts) do
    minutes = get_in(config, [:vitals, :minutes]) || 60
    facts = Map.put(facts, :minutes, minutes)
    key = "vitals:" <> DateTime.to_iso8601(window(facts.now, minutes))
    clock? = not written?(root, key)
    waits = waits(root, facts, clock?)
    read = fn -> read(root, config, facts) end

    clock =
      if clock? do
        horizon(root, facts.now)
        no_edit_alert(root, facts.now)

        figures =
          read.()
          |> Map.put("longest_wait", longest(waits))
          |> Map.put("drift", Lagrange.Loop.Drift.pass(root, facts))

        Lagrange.Loop.Predictions.score(root, facts.now,
          read: (facts[:seams] || [])[:prediction_read]
        )

        [write(root, key, figures, nil, facts)]
      else
        []
      end

    late =
      for w <- waits,
          w["median_s"] && w["elapsed_s"] > w["median_s"],
          wait_key = "vitals:wait:#{w["source"]}:#{w["run"]}",
          not written?(root, wait_key),
          do: write(root, wait_key, read.(), w, facts)

    clock ++ late
  end

  @horizon_s 12 * 3600

  # `coding-loop/FR-2040`: the open plan entries must reach 12 hours past the clock.
  defp horizon(root, now) do
    latest =
      for entry <- Orchestrator.list(root, kind: "plan"),
          entry.state != "done",
          {:ok, due, _} <- [DateTime.from_iso8601((entry.data || %{})["due"] || "")],
          do: due

    covered = max(DateTime.diff(Enum.max(latest, DateTime, fn -> now end), now), 0)

    if covered < @horizon_s do
      reason =
        "the plan covers #{Float.round(covered / 3600, 1)} h of the next 12 h: " <>
          "add plan items due up to #{DateTime.to_iso8601(DateTime.add(now, @horizon_s))}"

      Inbox.open(root, %{
        kind: "plan_horizon",
        addressee: "orchestrator",
        key: "plan_horizon",
        reason: reason,
        data: %{"covered_s" => covered}
      })

      Inbox.revise(root, "plan_horizon", reason)
    else
      Inbox.close(root, "plan_horizon")
    end
  end

  @no_edit_window_s 2 * 3600
  @no_edit_share 25

  # `coding-loop/FR-10297`: an orchestrator item while more than a quarter of the
  # coder turns of the last two hours made no edit.
  defp no_edit_alert(root, now) do
    %{"turns" => turns, "no_edit" => still} = no_edit(root, DateTime.add(now, -@no_edit_window_s))

    if still * 100 > @no_edit_share * turns do
      reason =
        "#{still} of #{turns} coder turns of the last 2 h made no edit, over #{@no_edit_share}%: " <>
          "read their stop notes and hold what they wait on (mix lagrange.loop metrics --no-edit)"

      data = %{"turns" => turns, "no_edit" => still}

      Inbox.open(root, %{
        kind: "no_edit_turns",
        addressee: "orchestrator",
        key: "no_edit_turns",
        reason: reason,
        data: data
      })

      Inbox.revise(root, "no_edit_turns", reason, data)
    else
      Inbox.close(root, "no_edit_turns")
    end
  end

  # The coder turns of `root` since `since`, and those that made no edit.
  defp no_edit(root, since) do
    turns =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind == "turn" and inserted_at >= ^since and
          fragment("coalesce(?->>'role', '')", data) != "reviewer"
      )

    still = Ash.Query.filter(turns, fragment("?->>'edited'", data) == "false")
    %{"turns" => Ash.count!(turns), "no_edit" => Ash.count!(still)}
  end

  @doc """
  The `no_edit_turns` figure of each clock `vitals` entry of `root` since
  `since`, oldest first, with its window (`coding-loop/FR-10297`).
  """
  @spec no_edit_hours(Path.t(), DateTime.t()) :: [map()]
  def no_edit_hours(root, since) do
    LedgerEntry
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "vitals" and inserted_at >= ^since and not like(key, "vitals:wait:%")
    )
    |> Ash.read!()
    |> Enum.map(&Map.put(&1.data["no_edit_turns"] || %{}, "window", &1.data["window"]))
  end

  defp write(root, key, read, wait, facts) do
    %{text: text, data: data} = entry(read, wait)
    {:ok, written} = Orchestrator.append(root, "vitals", key, text, data: data, at: facts.now)
    written
  end

  @doc """
  Records that the orchestrator acted on the `vitals` entry `key`
  (`coding-loop/FR-2039`): one `vitals_acted` entry naming the changes it
  `started` and the drafts it wrote. Refused for a key no `vitals` entry has.
  """
  @spec acted(Path.t(), String.t(), [String.t()], [String.t()], keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def acted(root, key, started, drafted, opts \\ []) do
    if written?(root, key) do
      text =
        "acted on #{key}: started #{Enum.join(started, ", ") |> none()}; " <>
          "drafted #{Enum.join(drafted, ", ") |> none()}"

      data = %{"started" => started, "drafted" => drafted}
      Orchestrator.put(root, "vitals_acted", key, text, Keyword.put(opts, :data, data))
    else
      {:error, "no vitals entry #{key}"}
    end
  end

  defp none(""), do: "none"
  defp none(text), do: text

  @doc "The newest `vitals` entry of `root` no `vitals_acted` entry names, a wait before a clock entry of the same time, or nil."
  @spec unacted(Path.t()) :: struct() | nil
  def unacted(root) do
    acted = MapSet.new(Orchestrator.list(root, kind: "vitals_acted"), & &1.key)

    root
    |> Orchestrator.list(kind: "vitals")
    |> Enum.reject(&MapSet.member?(acted, &1.key))
    |> Enum.max_by(&{DateTime.to_unix(&1.inserted_at, :microsecond), wait?(&1.key)}, fn -> nil end)
  end

  defp wait?("vitals:wait:" <> _), do: 1
  defp wait?(_key), do: 0

  @week_s 7 * 86_400
  @least 3

  @doc """
  The running waits of `root` at `:now`, each with its 7-day median, as the
  `vitals:wait` entries hold them, whether past their median or not.
  `:seams` as `record/3` takes them.
  """
  @spec running(Path.t(), keyword()) :: [map()]
  def running(root, opts),
    do: waits(root, %{now: opts[:now] || DateTime.utc_now(), seams: opts[:seams] || []}, true)

  defp waits(root, facts, all?) do
    seams = facts[:seams] || []
    history = (seams[:history] || (&Seat.history/0)).()
    status = seams[:gate_status] || (&Lagrange.Loop.HostFaults.gate_status/2)
    project = Seat.project(root)
    since = DateTime.to_unix(facts.now) - @week_s

    gates =
      for run <- (seams[:runs] || (&gate_runs/1)).(root),
          median = gate_median(history, run.kind, project, since),
          elapsed = DateTime.diff(facts.now, run.at),
          all? or (median && elapsed > median),
          status.(run.repo, run.run) == :running do
        %{
          "source" => "gate",
          "run" => run.run,
          "kind" => run.kind,
          "elapsed_s" => elapsed,
          "median_s" => median,
          "slowest_step" => slowest_step(history, project, since)
        }
      end

    gates ++ loop_waits(root, facts.now)
  end

  defp gate_runs(root) do
    for entry <- Orchestrator.list(root),
        run = (entry.data || %{})["gate_run"],
        is_binary(run) do
      %{
        run: run,
        repo: Path.basename(root),
        kind: entry.data["gate"] || "mix prepush",
        at: entry.inserted_at
      }
    end
    |> Enum.uniq_by(& &1.run)
  end

  defp samples(history, kind, project, since) do
    for %{"kind" => ^kind, "exit" => 0, "seconds" => s} = row <- history,
        row["project"] in [nil, project],
        epoch(row["at"]) >= since,
        do: s
  end

  defp gate_median(history, kind, project, since) do
    s = samples(history, kind, project, since)
    if length(s) >= @least, do: Seat.median(s)
  end

  defp slowest_step(history, project, since) do
    history
    |> Enum.map(& &1["kind"])
    |> Enum.filter(&(is_binary(&1) and String.starts_with?(&1, "step:")))
    |> Enum.uniq()
    |> Enum.flat_map(fn kind ->
      case samples(history, kind, project, since) do
        [] -> []
        s -> [%{"kind" => kind, "median_s" => Seat.median(s)}]
      end
    end)
    |> Enum.max_by(& &1["median_s"], fn -> nil end)
  end

  defp epoch(at) when is_integer(at), do: at

  defp epoch(at) when is_binary(at) do
    case Integer.parse(at) do
      {n, _} -> n
      :error -> 0
    end
  end

  defp epoch(_at), do: 0

  defp loop_waits(root, now) do
    loops = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    since = DateTime.add(now, -@week_s)
    waits = GateWait.open(now)

    ended =
      for l <- loops,
          l.outcome && l.finished_at && DateTime.compare(l.finished_at, since) != :lt,
          do: {l.kind, DateTime.diff(l.finished_at, l.inserted_at)}

    for l <- loops, is_nil(l.outcome) do
      samples = for {kind, s} <- ended, kind == l.kind, do: s

      %{
        "source" => "loop",
        "run" => l.id,
        "kind" => "loop " <> l.kind,
        "elapsed_s" => DateTime.diff(now, l.inserted_at),
        "median_s" => if(length(samples) >= @least, do: Seat.median(samples)),
        "seat_wait" => if(wait = waits[l.id], do: GateWait.said(wait, now))
      }
    end
  end

  defp longest([]), do: nil
  defp longest(waits), do: Enum.max_by(waits, & &1["elapsed_s"])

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

  def entry(read, wait) do
    step =
      case wait["slowest_step"] do
        %{"kind" => kind, "median_s" => s} -> ", slowest #{kind} #{span(s)}"
        _ -> ""
      end

    seat = if said = wait["seat_wait"], do: "; it " <> String.slice(said, 0, 120), else: ""

    text =
      "vitals wait: #{wait["kind"]} #{wait["run"]} #{span(wait["elapsed_s"])} against a 7-day median of " <>
        "#{span(wait["median_s"])}#{step}#{seat}; idle: load #{read["load_per_core"] || "unread"}/core, " <>
        "#{read["free_seats"] || "?"} free seats, #{read["free_lanes"]} of #{read["lane_cap"]} lanes free, " <>
        "#{length(read["runnable"])} runnable"

    %{text: String.slice(text, 0, 280), data: Map.put(read, "wait", wait)}
  end

  defp span(seconds) when seconds >= 3600, do: "#{Float.round(seconds / 3600, 1)} h"
  defp span(seconds), do: "#{div(seconds, 60)} min"

  defp window(now, minutes) do
    step = minutes * 60
    DateTime.from_unix!(div(DateTime.to_unix(now), step) * step)
  end

  defp written?(root, key),
    do: Orchestrator.list(root, kind: "vitals") |> Enum.any?(&(&1.key == key))

  defp read(root, _config, facts) do
    seams = facts[:seams] || []
    cpus = seams[:cpus] || Seat.load_cpus()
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
      "no_edit_turns" => no_edit(root, DateTime.add(facts.now, -3600)),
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
