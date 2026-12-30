defmodule Lagrange.Loop.Status do
  @moduledoc """
  What `mix lagrange.loop status` shows for one repository
  (`coding-loop/FR-034`, `coding-loop/FR-052`, `coding-loop/FR-053`): its
  runs, per change and loop the tokens, cost and wall time per closed
  task, per coder session its ramp-up, cache-read share, tokens per
  closed task, peak and budget, and over the last 20 closed tasks the
  figures that say whether the restart and batching pay, per tier, and
  the overflows. Figures from turns that reported no usage are marked
  incomplete. One line gives the checkout's lag behind the branch it
  follows, and the daily metrics its largest lag of loop code
  (`coding-loop/FR-967`). `health_metrics/3` is what `mix lagrange.loop metrics`
  prints (`coding-loop/FR-275`), after the lines of `chains/2`
  (`coding-loop/FR-493`). The archive-ready changes stand each with why it is
  not archived yet (`coding-loop/FR-10299`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.{Chains, Roadmap}
  alias Lagrange.Loop.{Config, HostProfile, Inbox, NextBuild, Runtime, Slot}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @window 20

  @doc """
  The status report of the repository at `root`, opening with the host
  profile's block when `profile` is given (`coding-loop/FR-140`). A live
  loop that waits for a slot of the profile's pool shows as `waiting for a
  slot` (`coding-loop/FR-588`), and one whose newest event is its turn's
  wait names what holds it (`coding-loop/FR-012`).
  """
  @spec report(Path.t(), HostProfile.t() | nil) :: String.t()
  def report(root, profile \\ nil) do
    {loops, runs, events} = rows(root)
    live = Enum.filter(loops, &is_nil(&1.outcome))
    m = Map.put(metrics(events), :slot_waiting, Slot.waiting(live, HostProfile.pool(profile)))
    text = format(loops, runs, m)

    text =
      red_main_line(root) <>
        untriaged_lines(root) <>
        Lagrange.Loop.PlanItems.warnings(root) <>
        output_line(root) <>
        standing_line(root) <>
        gate_spend_line(root) <>
        Lagrange.Loop.Seat.line(root) <>
        diverged_lines(root) <>
        Lagrange.Loop.PoolFiles.lines(root) <>
        holds(root) <>
        held_runs(root) <>
        machine_waits(root) <>
        archive_ready(root) <>
        backoff(root) <>
        handbacks(root) <>
        claims(root) <>
        in_progress(root) <>
        for_person(root) <>
        answers_waiting(root, profile) <>
        checkout_line(root) <>
        platform_line(root) <>
        next_line(root) <>
        Lagrange.Loop.PinWatch.lines(root) <>
        approved(root) <> text

    case profile do
      nil -> text
      profile -> Enum.join(HostProfile.lines(profile, Config.load(root)), "\n") <> "\n\n" <> text
    end
  end

  @doc """
  How far the checkout at `root` lags the branch it follows
  (`coding-loop/FR-967`, `Lagrange.Loop.CodeFollow.followed/2` of `base`):
  `commits` it lacks, `loop` those touching `config`'s `code_paths:`, and
  the commit times in Unix seconds of the oldest of each, `nil` for none.
  """
  @spec checkout_lag(Path.t(), keyword(), String.t()) :: map()
  def checkout_lag(root, config, base) do
    branch = Lagrange.Loop.CodeFollow.followed(root, base)
    range = "HEAD.." <> branch
    all = commit_times(root, [range])

    loop =
      case config[:code_paths] || [] do
        [] -> []
        paths -> commit_times(root, [range, "--" | Enum.map(paths, &(":(glob)" <> &1))])
      end

    %{
      branch: branch,
      commits: length(all),
      loop: length(loop),
      oldest: Enum.min(all, fn -> nil end),
      loop_oldest: Enum.min(loop, fn -> nil end)
    }
  end

  @doc "The whole hours from Unix second `since` to `now`; 0 for `nil`."
  @spec lag_hours(integer() | nil, integer()) :: non_neg_integer()
  def lag_hours(nil, _now), do: 0
  def lag_hours(since, now), do: max(div(now - since, 3600), 0)

  defp commit_times(root, args) do
    case Lagrange.Loop.Git.run(root, ["log", "--format=%ct" | args]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.map(&String.to_integer/1)
      {:error, _} -> []
    end
  end

  # coding-loop/FR-10245: the commit the watch runs beside the pin.
  defp platform_line(root),
    do: Runtime.line(Runtime.last(root)) <> "\n\n"

  defp platform(root) do
    with %{} = last <- Runtime.last(root) do
      last.data
      |> Map.take(["running", "pinned"])
      |> Map.put("since", DateTime.to_iso8601(last.inserted_at))
    end
  end

  # `coding-loop/FR-741`: why the checkout's next build is not made.
  defp next_line(root) do
    case Inbox.keyed(root, NextBuild.key(root)) do
      nil -> ""
      item -> "next build: #{item.reason}\n\n"
    end
  end

  defp checkout_line(root) do
    lag = checkout_lag(root, Config.load(root), Gatehouse.Base.ref(root))
    hours = lag_hours(lag.oldest, System.os_time(:second))

    "checkout: #{lag.commits} commits, #{hours} h behind #{lag.branch} (#{lag.loop} of loop code)\n\n"
  end

  # `coding-loop/FR-579`: the repository's task commits over its output window.
  defp output(root) do
    case Config.load(root)[:health][:output_minutes] do
      nil -> nil
      minutes -> Lagrange.Loop.NoOutput.summary(Path.expand(root), minutes, DateTime.utc_now())
    end
  end

  defp output_line(root) do
    landing =
      Lagrange.Loop.LandRatio.line(Lagrange.Loop.LandRatio.figures(root, DateTime.utc_now()))

    case output(root) do
      nil -> landing <> "\n\n"
      summary -> Lagrange.Loop.NoOutput.line(summary) <> "\n" <> landing <> "\n\n"
    end
  end

  # `coding-loop/FR-571`: a failed loop with neither a pending retry nor an
  # open item is an alarm.
  defp untriaged_lines(root) do
    case Lagrange.Loop.Failures.untriaged(root) do
      [] ->
        ""

      loops ->
        Enum.map_join(loops, "", fn {change, loop} ->
          "warning: #{change}: loop #{String.slice(loop.id, 0, 8)} failed with neither a pending retry nor an open item\n"
        end) <> "\n"
    end
  end

  defp red_main_line(root) do
    case red_main(root) do
      nil -> ""
      red -> "Red main: #{red}\n\n"
    end
  end

  defp standing_line(root) do
    standing = Config.load(root)[:standing]

    "Standing: " <>
      Enum.map_join(standing, ", ", fn {k, v} -> "#{k}: #{inspect(v)}" end) <> "\n\n"
  end

  @outcomes ~w(green red_agent red_main red_person harness capped)

  @doc """
  The `coding-loop/FR-527` figures of one day's `gate_run` and `turn`
  events: per outcome the count of gate runs and their summed wall time,
  and the coder turns, their wall time and those that made no edit. A
  `gate_run` with no outcome counts by its exit: 0 `green`, 75 `capped`,
  any other `red_agent`.
  """
  @spec gate_spend([map()]) :: map()
  def gate_spend(events) do
    runs = for %{kind: "gate_run", data: d} <- events, do: {spent_outcome(d), d["duration_ms"]}

    outcomes =
      Map.new(@outcomes, fn outcome ->
        mine = for {^outcome, ms} <- runs, do: ms || 0
        {outcome, %{"runs" => length(mine), "wall_ms" => Enum.sum(mine)}}
      end)

    turns = for %{kind: "turn", data: d} <- events, d["role"] != "reviewer", do: d
    still = Enum.filter(turns, &(&1["edited"] == false))
    wall = fn ts -> ts |> Enum.map(&(&1["wall_ms"] || 0)) |> Enum.sum() end

    %{
      "outcomes" => outcomes,
      "turns" => length(turns),
      "turns_wall_ms" => wall.(turns),
      "no_edit" => length(still),
      "no_edit_wall_ms" => wall.(still)
    }
  end

  defp spent_outcome(%{"outcome" => outcome}) when outcome in @outcomes, do: outcome
  defp spent_outcome(%{"exit" => 0}), do: "green"
  defp spent_outcome(%{"exit" => 75}), do: "capped"
  defp spent_outcome(_data), do: "red_agent"

  # The newest `gate_spend` as one line (`coding-loop/FR-527`).
  defp gate_spend_line(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "gate_spend")
    |> Ash.read!()
    |> List.last()
    |> case do
      %{data: %{"outcomes" => outcomes} = d} ->
        ms = fn o -> get_in(outcomes, [o, "wall_ms"]) || 0 end
        total = @outcomes |> Enum.map(ms) |> Enum.sum()
        hours = Enum.map_join(@outcomes, ", ", &"#{&1} #{Float.round(ms.(&1) / 3_600_000, 1)} h")

        "Gate time #{d["day"]}: #{hours}; #{percent(total - ms.("green"), total)} of gate time " <>
          "not green; #{percent(d["no_edit"], d["turns"])} of #{d["turns"]} coder turns made " <>
          "no edit\n\n"

      _ ->
        ""
    end
  end

  defp percent(_part, total) when total in [0, nil], do: "0%"
  defp percent(part, total), do: "#{round(part * 100 / total)}%"

  defp diverged_lines(root) do
    Item
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(like(key, "diverged:%"))
    |> Ash.read!()
    |> case do
      [] -> ""
      items -> Enum.map_join(items, "", &"Diverged: #{&1.reason}\n") <> "\n"
    end
  end

  @doc """
  The sha and the log path or reason in `lagrange-green-failed` of the mirror `root` was cloned
  from (`coding-loop/FR-238`), or `nil`.
  """
  @spec red_main(Path.t()) :: String.t() | nil
  def red_main(root) do
    with {:ok, origin} <- Lagrange.Loop.Git.run(root, ["remote", "get-url", "origin"]),
         {:ok, text} <- File.read(Path.join(origin, "lagrange-green-failed")) do
      case text |> String.trim() |> String.split("\t", parts: 2) do
        [sha, why] -> "#{sha} #{why}"
        [""] -> nil
        [other] -> other
      end
    else
      _ -> nil
    end
  end

  @doc """
  The loop's autonomy in `root` per UTC day for the `days` days up to
  `now`, oldest first, and a total row: idle hours with work, red base
  hours, failed units, parked changes, interventions, units the OOM killer
  ended (`coding-loop/FR-322`), refused starts and crashed loops
  (`coding-loop/FR-314`), whether the day ran `unattended`, and the turn
  figures of `adherence/1` (`coding-loop/FR-482`).
  """
  @spec health_metrics(Path.t(), pos_integer(), DateTime.t()) :: [map()]
  def health_metrics(root, days, now), do: health_rows(root, days, now)

  @doc """
  What `mix lagrange.loop metrics` prints: `health_metrics/3` with the
  steward's figures of `Lagrange.Loop.Steward.Metrics` (`coding-loop/FR-369`)
  and the orchestrator's wakes of `Lagrange.Loop.Steward.Wakes` merged into
  each day and the total, with the seat's coding share and idle minutes by
  cause of `Lagrange.Loop.Seat.days/3` (`coding-loop/FR-562`), from the verdict stream at `opts[:stream]`
  (default `Lagrange.Loop.Verdicts.path/0`) and the policy at
  `opts[:policy]` (default the host's).
  """
  @spec metrics(Path.t(), pos_integer(), DateTime.t(), keyword()) :: [map()]
  def metrics(root, days, now, opts \\ []) do
    rows = Lagrange.Loop.Verdicts.read(opts[:stream] || Lagrange.Loop.Verdicts.path())

    events = Event |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()

    answered =
      for e <- events,
          e.kind == "answered",
          e.task_run_id,
          do: %{run: e.task_run_id, data: e.data}

    today = DateTime.to_date(now)
    dates = Enum.to_list(Date.range(Date.add(today, 1 - days), today))
    figures = Lagrange.Loop.Steward.Metrics.days(dates, Path.basename(root), rows, answered, now)
    sessions = Lagrange.Loop.Steward.Wakes.settings(opts).orchestrator

    wakes =
      Lagrange.Loop.Steward.Wakes.days(dates, Lagrange.Loop.Steward.Wakes.wakes(root, sessions))

    blocked = Lagrange.Loop.Blocked.days(dates, events)
    seat = Lagrange.Loop.Seat.days(root, dates, now)
    failed = Lagrange.Loop.Failures.days(root, dates)

    turns = Lagrange.Loop.TurnShare.days(dates, events)

    [health_metrics(root, days, now), figures, wakes, blocked, seat, failed, turns]
    |> Enum.zip_with(fn maps -> Enum.reduce(maps, &Map.merge(&2, &1)) end)
  end

  defp health_rows(root, days, now) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in [
          "base_red",
          "base_green",
          "orphaned",
          "unit_ended",
          "intervention",
          "finish_parked",
          "oom_killed",
          "refused_start",
          "crashed",
          "turn",
          "closed",
          "checkout_lag"
        ]
      )
      |> Ash.read!()

    lags =
      events
      |> Enum.filter(&(&1.kind == "checkout_lag"))
      |> Enum.sort_by(& &1.inserted_at, DateTime)
      |> Enum.map(&{&1.inserted_at, &1.data})

    items = Item |> Ash.Query.filter(repo_root == ^root) |> Ash.read!()

    stalls =
      for %{kind: "stall", data: %{"since" => since}} = i <- items,
          {:ok, from, _} <- [DateTime.from_iso8601(since)],
          do: {from, i.closed_at || now}

    parked_idle = for %{kind: "host_idle"} = i <- items, do: {i.inserted_at, i.closed_at || now}

    reds =
      events
      |> Enum.filter(&(&1.kind in ["base_red", "base_green"]))
      |> Enum.chunk_while(
        nil,
        fn
          %{kind: "base_red"} = e, nil -> {:cont, e.inserted_at}
          %{kind: "base_green"} = e, from when from != nil -> {:cont, {from, e.inserted_at}, nil}
          _e, acc -> {:cont, acc}
        end,
        fn
          nil -> {:cont, nil}
          from -> {:cont, {from, now}, nil}
        end
      )

    parked =
      for(i <- items, i.kind in ["orphaned", "question"], i.change, do: {i.change, i.inserted_at}) ++
        for e <- events, e.kind == "finish_parked", e.change, do: {e.change, e.inserted_at}

    today = DateTime.to_date(now)

    rows =
      for d <- Date.range(Date.add(today, 1 - days), today) do
        from = DateTime.new!(d, ~T[00:00:00])
        to = Enum.min([DateTime.add(from, 86_400), now], DateTime)
        on = &(Date.compare(DateTime.to_date(&1), d) == :eq)

        day(
          Date.to_iso8601(d),
          hours(stalls, from, to),
          minutes(parked_idle, from, to),
          hours(reds, from, to),
          failed_units(Enum.filter(events, &on.(&1.inserted_at))),
          for({c, at} <- parked, on.(at), uniq: true, do: c),
          Enum.count(events, &(&1.kind == "intervention" and on.(&1.inserted_at))),
          Enum.count(events, &(&1.kind == "oom_killed" and on.(&1.inserted_at))),
          Enum.count(events, &(&1.kind == "refused_start" and on.(&1.inserted_at))),
          Enum.count(events, &(&1.kind == "crashed" and on.(&1.inserted_at)))
        )
        |> Map.merge(adherence(Enum.filter(events, &on.(&1.inserted_at))))
        |> Map.merge(lag_day(lags, from, to))
      end

    total =
      day(
        "total",
        rows |> Enum.map(& &1["idle_hours"]) |> Enum.sum() |> Float.round(2),
        rows |> Enum.map(& &1["idle_parked_minutes"]) |> Enum.sum(),
        rows |> Enum.map(& &1["red_hours"]) |> Enum.sum() |> Float.round(2),
        rows |> Enum.map(& &1["failed_units"]) |> Enum.sum(),
        rows |> Enum.flat_map(& &1["parked_changes"]) |> Enum.uniq(),
        rows |> Enum.map(& &1["interventions"]) |> Enum.sum(),
        rows |> Enum.map(& &1["oom_killed"]) |> Enum.sum(),
        rows |> Enum.map(& &1["refused"]) |> Enum.sum(),
        rows |> Enum.map(& &1["crashed"]) |> Enum.sum()
      )
      |> Map.merge(adherence(Enum.filter(events, &in_days?(&1.inserted_at, today, days))))
      |> Map.merge(
        for key <- ["checkout_lag_commits", "checkout_lag_hours"],
            into: %{},
            do: {key, rows |> Enum.map(& &1[key]) |> Enum.max()}
      )

    Enum.map(rows ++ [total], &Map.delete(&1, "parked_changes"))
  end

  # `coding-loop/FR-967`: the largest lag of loop code in force during the day,
  # each `checkout_lag` event holding until the next one.
  defp lag_day(lags, from, to) do
    nexts = Enum.map(Enum.drop(lags, 1), &elem(&1, 0)) ++ [nil]

    held =
      for {{at, data}, next} <- Enum.zip(lags, nexts),
          DateTime.compare(at, to) == :lt,
          next == nil or DateTime.compare(next, from) == :gt,
          do: {Enum.min([next || to, to], DateTime), data}

    %{
      "checkout_lag_commits" =>
        held |> Enum.map(fn {_, d} -> d["loop"] || 0 end) |> Enum.max(fn -> 0 end),
      "checkout_lag_hours" =>
        held |> Enum.map(fn {until, d} -> held_hours(d, until) end) |> Enum.max(fn -> 0.0 end)
    }
  end

  defp held_hours(%{"loop" => n, "loop_oldest" => since}, until) when n > 0 and is_integer(since),
    do: Float.round(max(DateTime.to_unix(until) - since, 0) / 3600, 2)

  defp held_hours(_data, _until), do: 0.0

  defp in_days?(at, today, days) do
    d = DateTime.to_date(at)
    Date.compare(d, Date.add(today, 1 - days)) != :lt and Date.compare(d, today) != :gt
  end

  # The targets of `coding-loop/FR-482`: tool wait under 40 percent of the
  # turns' wall time and at least 1.4 tool calls per tool message.
  @wait_target 40
  @tools_target 1.4

  @doc "The tool-wait share target in percent and the tools-per-message target (`coding-loop/FR-482`)."
  @spec targets() :: %{wait: number(), tools_per_message: number()}
  def targets, do: %{wait: @wait_target, tools_per_message: @tools_target}

  @doc """
  The turn figures of `events` (`coding-loop/FR-482`): `wait`, the percent
  of the `wall_ms` of the coder turns that hold `tool_wait_ms` spent outside
  model calls; `tools_per_message`, their `tool_calls` over their
  `tool_messages`; `cache_per_task`, the mean `cache_read` of the `closed`
  events; each `nil` when no event holds it, and `misses`, the column names
  of the figures that miss their target.
  """
  @spec adherence([map()]) :: map()
  def adherence(events) do
    turns = Enum.filter(events, &(&1.kind == "turn" and &1.data["role"] != "reviewer"))

    timed =
      Enum.filter(turns, &(is_number(&1.data["tool_wait_ms"]) and is_number(&1.data["wall_ms"])))

    batched = Enum.filter(turns, &is_number(&1.data["tool_messages"]))
    reads = for %{kind: "closed", data: %{"cache_read" => n}} when is_number(n) <- events, do: n

    wait = ratio(timed, "tool_wait_ms", "wall_ms", &Float.round(&1 * 100, 1))
    tools = ratio(batched, "tool_calls", "tool_messages", &Float.round(&1, 2))
    cache = if reads == [], do: nil, else: round(Enum.sum(reads) / length(reads))

    misses =
      if(wait && wait >= @wait_target, do: ["wait"], else: []) ++
        if tools && tools < @tools_target, do: ["tools/msg"], else: []

    %{
      "wait" => wait,
      "tools_per_message" => tools,
      "cache_per_task" => cache,
      "misses" => misses
    }
  end

  # `polls` has target 0 (`coding-loop/FR-484`): any poll that got through misses.
  @polls_target 0

  @doc """
  One row per change over the last `days` UTC days up to `now`
  (`coding-loop/FR-484`): its coder `turns`, the `wait` and
  `tools_per_message` of `adherence/1`, the sums of `refused_waits` and
  `polls` over the turns that hold them (`nil` when none does), and
  `misses`, the columns that miss their target, `polls` above 0 among them.
  Rows are in change order.
  """
  @spec by_change(Path.t(), pos_integer(), DateTime.t()) :: [map()]
  def by_change(root, days, now) do
    today = DateTime.to_date(now)
    from = DateTime.new!(Date.add(today, 1 - days), ~T[00:00:00])
    to = DateTime.new!(Date.add(today, 1), ~T[00:00:00])

    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "turn" and not is_nil(change) and inserted_at >= ^from and inserted_at < ^to and
        (is_nil(data[:role]) or data[:role] != "reviewer")
    )
    |> Ash.read!()
    |> Enum.group_by(& &1.change)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {change, turns} ->
      figures = adherence(turns)
      polls = held_sum(turns, "polls")

      %{
        "change" => change,
        "turns" => length(turns),
        "wait" => figures["wait"],
        "tools_per_message" => figures["tools_per_message"],
        "refused_waits" => held_sum(turns, "refused_waits"),
        "polls" => polls,
        "misses" =>
          figures["misses"] ++ if(polls && polls > @polls_target, do: ["polls"], else: [])
      }
    end)
  end

  defp held_sum(events, key) do
    case for(e <- events, is_number(e.data[key]), do: e.data[key]) do
      [] -> nil
      held -> Enum.sum(held)
    end
  end

  defp ratio(events, top, bottom, shape) do
    over = events |> Enum.map(&(&1.data[bottom] || 0)) |> Enum.sum()

    if over > 0,
      do: shape.((events |> Enum.map(&(&1.data[top] || 0)) |> Enum.sum()) / over),
      else: nil
  end

  # `coding-loop/FR-662`: the units of one day that failed, each once: an
  # orphaned or a collected one whose exit is not an outcome code.
  defp failed_units(events) do
    units =
      for e <- events,
          e.kind in ["orphaned", "unit_ended"],
          unit = e.data["unit"],
          failed_unit?(e),
          uniq: true,
          do: unit

    length(units)
  end

  # A unit already unloaded reads exit 0, and a loop that ended 0 is no orphan.
  defp failed_unit?(%{kind: "orphaned", data: %{"status" => "0"}}), do: true

  defp failed_unit?(%{data: data}),
    do: Lagrange.Loop.Units.failure?(data["status"] || data["code"])

  defp day(day, idle, parked_idle, red, failed, parked, interventions, oom, refused, crashed) do
    %{
      "day" => day,
      "idle_hours" => idle,
      "idle_parked_minutes" => parked_idle,
      "red_hours" => red,
      "failed_units" => failed,
      "parked" => length(parked),
      "parked_changes" => parked,
      "interventions" => interventions,
      "oom_killed" => oom,
      "refused" => refused,
      "crashed" => crashed,
      "unattended" =>
        interventions == 0 and idle == 0 and parked_idle == 0 and failed == 0 and oom == 0 and
          refused == 0 and
          crashed == 0
    }
  end

  defp minutes(periods, from, to), do: round(seconds(periods, from, to) / 60)

  defp hours(periods, from, to), do: Float.round(seconds(periods, from, to) / 3600, 2)

  defp seconds(periods, from, to) do
    for {a, b} <- periods, reduce: 0 do
      acc ->
        overlap =
          DateTime.diff(Enum.min([b, to], DateTime), Enum.max([a, from], DateTime))

        acc + max(overlap, 0)
    end
  end

  # `coding-loop/FR-037`: the runs that wait on the person, each with its reason.
  defp for_person(root) do
    case Inbox.person_runs(root) do
      [] -> ""
      runs -> Enum.join(["For the person:" | Enum.map(runs, &("  " <> &1))], "\n") <> "\n\n"
    end
  end

  # `coding-loop/FR-346`: the in-progress changes the watch does not start.
  defp in_progress(root) do
    case for(i <- Lagrange.Loop.Inbox.items(root), i.kind == "in_progress", do: i) do
      [] ->
        ""

      items ->
        Enum.join(["In progress:" | Enum.map(items, &"  #{&1.change}: #{&1.reason}")], "\n") <>
          "\n\n"
    end
  end

  @doc """
  The dependency chains of the tree at `root` under the met rule, each
  figure beside its ceiling, `nil` when unset (`coding-loop/FR-493`,
  `verification/FR-1295`): the waiting share, the longest chain with its
  ends, and the changes with every task ticked that are not archived.
  """
  @spec chains(Path.t(), keyword() | nil, map() | nil) :: map()
  def chains(root, settings \\ nil, roadmap \\ nil) do
    roadmap = roadmap || Roadmap.build(root, settings || Gatehouse.OpenSpec.settings(root))
    f = Chains.figures(roadmap, :met)
    ceilings = Chains.ceilings(root)
    chain = f.longest_chain

    %{
      "waiting_share" => %{"value" => f.waiting_share, "ceiling" => ceilings.waiting_share},
      "longest_chain" => %{
        "value" => chain.length,
        "ceiling" => ceilings.longest_chain,
        "from" => chain.from,
        "to" => chain.to
      },
      "finished" => %{"value" => length(f.finished), "changes" => f.finished}
    }
  end

  @doc "The lines `metrics` opens with for `chains/2`."
  @spec chain_lines(map()) :: [String.t()]
  def chain_lines(%{"waiting_share" => share, "longest_chain" => chain, "finished" => done}) do
    ends = if chain["from"], do: ", from #{chain["from"]} to #{chain["to"]}", else: ""
    names = if done["changes"] != [], do: " (#{Enum.join(done["changes"], ", ")})", else: ""

    [
      "waiting on a dependency: #{share["value"]}%" <> beside(share["ceiling"], "%"),
      "longest chain: #{chain["value"]}#{ends}" <> beside(chain["ceiling"], ""),
      "every task ticked, not archived: #{done["value"]}#{names}"
    ]
  end

  defp beside(nil, _unit), do: ""
  defp beside(ceiling, unit), do: ", ceiling #{ceiling}#{unit}"

  @doc "Each figure of `chains/2` above its set ceiling, as one clause."
  @spec over_ceilings(map()) :: [String.t()]
  def over_ceilings(chains) do
    for {key, label, unit} <- [
          {"waiting_share", "waiting share", "%"},
          {"longest_chain", "longest chain", ""}
        ],
        %{"value" => value, "ceiling" => ceiling} = chains[key],
        ceiling != nil and value > ceiling,
        do: "#{label} #{value}#{unit} is above its ceiling #{ceiling}#{unit}"
  end

  defp holds(root) do
    case Lagrange.Loop.PriorityHold.lines(root) do
      [] -> ""
      lines -> Enum.join(["Holds:" | lines], "\n") <> "\n\n"
    end <> lifts(root)
  end

  # `coding-loop/FR-2065`: the last lifts a resume gave a reason for.
  defp lifts(root) do
    case Lagrange.Loop.HoldLift.lines(root) do
      [] -> ""
      lines -> Enum.join(["Lifts:" | lines], "\n") <> "\n\n"
    end
  end

  # `coding-loop/FR-779`: the runs a blocked note holds on a wait, with no ask.
  defp held_runs(root) do
    case Lagrange.Loop.Blocked.lines(root) do
      [] -> ""
      lines -> Enum.join(["Held on a wait:" | lines], "\n") <> "\n\n"
    end
  end

  defp machine_waits(root) do
    case Lagrange.Loop.Inbox.state_lines(root) do
      [] -> ""
      lines -> Enum.join(["Waiting:" | lines], "\n") <> "\n\n"
    end
  end

  defp archive_ready(root) do
    case archive_ready_lines(root) do
      [] -> ""
      lines -> Enum.join(["Archive-ready:" | lines], "\n") <> "\n\n"
    end
  end

  @finish_kinds ~w(finish_parked archive_refused land_red rest_refused archived harness_fault)

  @doc """
  One line per open change of `root` that is archive-ready, with why it is
  not archived yet (`coding-loop/FR-10299`): every task ticked or deferred,
  or every open task deferred or held on another change; the reason is the
  change's last finish event, or that no finish has run.
  """
  @spec archive_ready_lines(Path.t()) :: [String.t()]
  def archive_ready_lines(root) do
    tree = Gatehouse.OpenSpec.Tree.load(root, Gatehouse.OpenSpec.settings(root))
    holds = Lagrange.Loop.Blocked.held(root)

    ready =
      for change <- tree.changes,
          tasks = Gatehouse.OpenSpec.Tasks.parse(change.tasks),
          held = for({%{change: c, task: t}, _} <- holds, c == change.id, do: t),
          Gatehouse.OpenSpec.DependencyMet.finished?(tasks) or
            Lagrange.Loop.Followup.rest(tasks, held) != [],
          do: change.id

    last = last_finish(root, ready)
    for id <- ready, do: "  #{id}: " <> why_unarchived(last[id])
  end

  defp last_finish(_root, []), do: %{}

  defp last_finish(root, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change in ^ids and kind in ^@finish_kinds)
    |> Ash.Query.distinct(:change)
    |> Ash.Query.distinct_sort(inserted_at: :desc, seq: :desc)
    |> Ash.read!()
    |> Map.new(&{&1.change, &1})
  end

  defp why_unarchived(nil), do: "no finish has run; the next run of it archives it"
  defp why_unarchived(%{kind: "archived", data: d}), do: "archived at #{d["commit"]}, not landed"
  defp why_unarchived(%{kind: kind, data: d}), do: "#{kind}: " <> String.slice(detail(d), 0, 200)

  defp detail(%{"reason" => r}) when is_binary(r), do: r
  defp detail(%{"findings" => [f | _]}) when is_binary(f), do: f

  defp detail(%{"tail" => t}) when is_binary(t),
    do: t |> String.split("\n", trim: true) |> List.last("")

  defp detail(_data), do: "see mix lagrange.loop log"

  # `coding-loop/FR-302`: the handed-back changes backing off, with their deadlines.
  defp backoff(root) do
    case Lagrange.Loop.Backoff.lines(Path.expand(root), DateTime.utc_now()) do
      [] -> ""
      lines -> Enum.join(["Backing off:" | Enum.map(lines, &("  " <> &1))], "\n") <> "\n\n"
    end
  end

  # `coding-loop/FR-733`: the recorded answers past the watch's share of deliveries.
  defp answers_waiting(root, profile) do
    case Lagrange.Loop.Watch.answers_waiting(root, profile, Lagrange.Env.get("PATH", "")) do
      0 -> ""
      n -> "#{n} answers wait for a delivery slot\n\n"
    end
  end

  # The changes the base holds approved in the watch's start order, each
  # with the changes waiting on it and an inherited priority's source
  # (`coding-loop/FR-492`), then those only the checkout holds approved
  # (`coding-loop/FR-731`).
  defp approved(root) do
    case Lagrange.Loop.Watch.approved_on_base(root, Gatehouse.Base.ref(root)) do
      {[], []} ->
        ""

      {lines, here} ->
        rows = if lines == [], do: [], else: ["Approved:" | Enum.map(lines, &("  " <> &1))]
        Enum.join(rows ++ here, "\n") <> "\n\n"
    end
  end

  defp handbacks(root) do
    case Lagrange.Loop.Handbacks.lines(root) do
      [] -> ""
      lines -> Enum.join(lines, "\n") <> "\n\n"
    end
  end

  # `coding-loop/FR-395/S2`, `coding-loop/FR-392`: the live claims on the
  # remote, with their holder's branch, host and age.
  defp claims(root) do
    case Lagrange.Loop.Claims.live(root) do
      [] ->
        "Claims: none\n\n"

      claims ->
        Enum.join(
          ["Claims:" | Enum.map(claims, &"  #{&1.change}: claimed by #{&1.holder}, #{age(&1)}")],
          "\n"
        ) <>
          "\n\n"
    end
  end

  defp age(%{time: nil}), do: "age unknown"
  defp age(%{time: at}), do: Lagrange.Loop.HoldLift.age(at) <> " old"

  defp claims_json(root) do
    for c <- Lagrange.Loop.Claims.live(root) do
      %{
        "change" => c.change,
        "branch" => c.branch,
        "host" => c.host,
        "since" => c.time && DateTime.to_iso8601(c.time),
        "age_minutes" => c.time && div(DateTime.diff(DateTime.utc_now(), c.time), 60)
      }
    end
  end

  @doc "The report of `report/2` as data for `status --json`."
  @spec json(Path.t(), HostProfile.t()) :: map()
  def json(root, profile) do
    {loops, runs, events} = rows(root)

    %{
      "profile" => HostProfile.block(profile, Config.load(root)),
      "red_main" => red_main(root),
      "loops" =>
        Enum.map(loops, &%{"id" => &1.id, "changes" => &1.changes, "outcome" => &1.outcome}),
      "runs" =>
        Enum.map(
          runs,
          &%{
            "id" => &1.id,
            "loop" => &1.loop_id,
            "change" => &1.change,
            "task" => &1.task,
            "state" => &1.state,
            "ask" => &1.ask
          }
        ),
      "metrics" => metrics(events),
      "output" => output(root),
      "handbacks" => Lagrange.Loop.Handbacks.json(root),
      "pins" => Lagrange.Loop.PinWatch.json(root),
      "platform" => platform(root),
      "claims" => claims_json(root)
    }
  end

  defp rows(root) do
    root = Path.expand(root)
    loops = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    runs = TaskRun |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    events = Event |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    running = for r <- runs, r.state == :running, do: r.loop_id
    ended = for l <- loops, l.outcome != nil, l.id in running, do: l.id
    answering = Lagrange.Loop.Reap.answering(ended)

    loops =
      for l <- loops,
          do: if(l.id in answering, do: %{l | outcome: nil, finished_at: nil}, else: l)

    {loops, runs, events}
  end

  @doc "The figures of `events` (`kind`, `data`, `loop_id`, `change`), in order."
  @spec metrics([map()]) :: map()
  def metrics(events) do
    turns = Enum.filter(events, &(&1.kind == "turn" and &1.data["role"] != "reviewer"))
    closed = Enum.filter(events, &(&1.kind == "closed"))
    sessions = sessions(turns, closed)
    recent = Enum.take(closed, -@window)
    recent_sessions = recent |> Enum.map(& &1.data["session"]) |> Enum.uniq()
    in_recent = Enum.filter(sessions, &(&1.id in recent_sessions))
    {one, more} = Enum.split_with(in_recent, &(&1.closed == 1))

    ended =
      events
      |> Enum.filter(
        &(&1.kind == "closed" or (&1.kind == "verdict" and &1.data["verdict"] != "waiting") or
            parked?(&1))
      )
      |> Enum.take(-@window)
      |> MapSet.new(&{&1.loop_id, &1.change, &1.data["task"]})

    restarts =
      Enum.filter(
        events,
        &(&1.kind == "restart" and MapSet.member?(ended, {&1.loop_id, &1.change, &1.data["task"]}))
      )

    overflows = events |> decided_overflows() |> Enum.take(-@window)

    %{
      changes: per_change(closed, sessions),
      sessions: sessions,
      recent: %{
        tasks: length(recent),
        first_pass: share(recent, & &1.data["first_pass"]),
        repairs: mean(Enum.map(recent, & &1.data["repairs"])),
        restarts_ran: length(restarts),
        restarts_converged: Enum.count(recent, & &1.data["restarted"]),
        one: kind_figures(one, recent),
        more: kind_figures(more, recent),
        tiers: tiers(recent),
        complete: Enum.all?(recent, &(&1.data["complete"] != false))
      },
      overflows: Enum.map(overflows, & &1.data),
      arms: arms(closed, sessions),
      skipped: skipped(events),
      crashes: for(e <- events, e.kind == "crashed", into: %{}, do: {e.loop_id, e.data["class"]}),
      watched: for(e <- events, e.kind == "watch_started", uniq: true, do: e.loop_id),
      outcomes: outcome_counts(overflows, closed),
      stops: stops(events),
      turns_waiting: turns_waiting(events)
    }
    |> rules()
  end

  # By loop id, who stopped it and why (`coding-loop/FR-397`).
  defp stops(events) do
    for %{kind: "loop_ended", data: %{"outcome" => "stopped"} = d} = e <- events,
        into: %{},
        do: {e.loop_id, %{by: d["by"] || "person", reason: d["reason"] || "stopped"}}
  end

  # Each loop whose newest event is a wait of its turn, with what holds it.
  defp turns_waiting(events) do
    for {id, %{kind: "turn_waiting", data: data}} <- Map.new(events, &{&1.loop_id, &1}),
        into: %{},
        do: {id, ", its turn waits on " <> held_by(data)}
  end

  defp held_by(%{"lanes" => lanes, "source" => source}), do: "lanes: #{lanes} (#{source})"
  defp held_by(%{"limit_until" => until}), do: "a usage limit until #{until}"
  defp held_by(%{"reason" => reason}), do: "the load: #{reason}"
  defp held_by(_data), do: "the machine"

  defp stopped_by(nil), do: ""
  defp stopped_by(%{by: by, reason: reason}), do: " by #{by}: #{reason}"

  # Per arm the closed tasks and, from `kind_figures/2` over the sessions
  # that closed them, the sessions, ramp-up and tokens per closed task
  # (`coding-loop/FR-254`, `coding-loop/FR-350`).
  defp arms(closed, sessions) do
    closed
    |> Enum.filter(& &1.data["arm"])
    |> Enum.group_by(& &1.data["arm"])
    |> Enum.sort_by(&elem(&1, 0), :desc)
    |> Enum.map(fn {arm, done} ->
      %{
        arm: arm,
        closed: length(done),
        tokens: round(mean(Enum.map(done, & &1.data["tokens"]))),
        cost: Float.round(mean(Enum.map(done, & &1.data["cost_usd"])), 4),
        first_pass: share(done, & &1.data["first_pass"]),
        repairs: mean(Enum.map(done, & &1.data["repairs"]))
      }
      |> Map.merge(arm_figures(done, sessions))
    end)
  end

  defp arm_figures(done, sessions) do
    ids = MapSet.new(done, & &1.data["session"])
    held = Enum.filter(sessions, &MapSet.member?(ids, &1.id))
    held |> kind_figures(done) |> Map.take([:sessions, :tokens_per_task, :ramp_per_task])
  end

  defp skipped(events) do
    events
    |> Enum.filter(&(&1.kind == "skipped"))
    |> Enum.reverse()
    |> Enum.uniq_by(&{&1.change, &1.data["task"]})
    |> Enum.reverse()
    |> Enum.map(&%{change: &1.change, task: &1.data["task"], reason: &1.data["reason"]})
  end

  defp decided_overflows(events) do
    events
    |> Enum.reduce([], fn
      %{kind: "overflow"} = e, acc ->
        [e | acc]

      %{kind: "outcome"} = d, acc ->
        key = {d.loop_id, d.change, d.data["task"]}

        {before, rest} =
          Enum.split_while(
            acc,
            &({&1.loop_id, &1.change, &1.data["task"]} != key or &1.data["outcome"] != "choose")
          )

        case rest do
          [o | older] ->
            before ++
              [%{o | data: Map.merge(o.data, Map.take(d.data, ["outcome", "reason"]))} | older]

          [] ->
            acc
        end

      _, acc ->
        acc
    end)
    |> Enum.reverse()
  end

  defp parked?(%{kind: "verdict", data: %{"verdict" => "waiting"}}), do: true
  defp parked?(_), do: false

  # A turn's tokens before its first edit, weighted by price (`coding-loop/FR-1649`): a row
  # written before the raw figure was kept beside it holds raw tokens, converted at its turn's
  # weighted-to-raw ratio when the row holds both.
  defp ramp(%{"before_first_edit_raw" => _} = data), do: data["before_first_edit"] || 0

  defp ramp(%{"before_first_edit" => n, "weighted" => w} = data)
       when is_integer(n) and is_integer(w) do
    raw = Enum.sum(Enum.map(~w(input cache_creation cache_read output), &(data[&1] || 0)))
    if raw > 0, do: round(n * w / raw), else: n
  end

  defp ramp(data), do: data["before_first_edit"] || 0

  defp sessions(turns, closed) do
    turns
    |> Enum.group_by(& &1.data["session"])
    |> Enum.map(fn {id, turns} ->
      done = Enum.filter(closed, &(&1.data["session"] == id))
      {before, rest} = Enum.split_while(turns, &(&1.data["edited"] != true))
      first_edit = List.first(rest)

      ramp =
        Enum.sum(Enum.map(before, &ramp(&1.data))) +
          if(first_edit, do: ramp(first_edit.data), else: 0)

      sum = fn key -> turns |> Enum.map(&(&1.data[key] || 0)) |> Enum.sum() end
      held = sum.("input") + sum.("cache_creation") + sum.("cache_read")
      tokens = held + sum.("output")
      last = List.last(turns)

      %{
        id: id,
        loop_id: hd(turns).loop_id,
        change: hd(turns).change,
        closed: length(done),
        tasks: Enum.map(done, & &1.data["task"]),
        ramp: ramp,
        tokens: tokens,
        cache_read_share: if(held > 0, do: sum.("cache_read") / held, else: 0.0),
        tokens_per_task: if(done != [], do: div(tokens, length(done))),
        start: hd(turns).data["start_context"],
        peak: last.data["peak"] || 0,
        budget: last.data["budget"] || Enum.find_value(done, & &1.data["budget"]),
        first_pass: share(done, & &1.data["first_pass"]),
        complete: Enum.all?(turns, & &1.data["usage_reported"])
      }
    end)
  end

  defp per_change(closed, sessions) do
    closed
    |> Enum.group_by(&{&1.loop_id, &1.change})
    |> Enum.map(fn {{loop, change}, done} ->
      n = length(done)
      per = fn key -> div(done |> Enum.map(&(&1.data[key] || 0)) |> Enum.sum(), n) end
      own = Enum.filter(sessions, &(&1.loop_id == loop and &1.change == change and &1.closed > 0))

      %{
        loop_id: loop,
        change: change,
        closed: n,
        tokens: per.("tokens"),
        input: per.("input"),
        cache_creation: per.("cache_creation"),
        cache_read: per.("cache_read"),
        output: per.("output"),
        cost_usd:
          Float.round((done |> Enum.map(&(&1.data["cost_usd"] || 0)) |> Enum.sum()) / n, 4),
        wall_ms: per.("wall_ms"),
        ramp: div(own |> Enum.map(& &1.ramp) |> Enum.sum(), n),
        complete: Enum.all?(done, &(&1.data["complete"] != false))
      }
    end)
  end

  defp kind_figures(sessions, recent) do
    ids = Enum.map(sessions, & &1.id)
    tasks = Enum.filter(recent, &(&1.data["session"] in ids))
    closed = Enum.sum(Enum.map(sessions, & &1.closed))

    %{
      sessions: length(sessions),
      tokens_per_task: if(closed > 0, do: div(Enum.sum(Enum.map(sessions, & &1.tokens)), closed)),
      ramp_per_task: if(closed > 0, do: div(Enum.sum(Enum.map(sessions, & &1.ramp)), closed)),
      first_pass: share(tasks, & &1.data["first_pass"])
    }
  end

  defp tiers(recent) do
    recent
    |> Enum.group_by(&{&1.data["role"], &1.data["radius"], &1.data["model"]})
    |> Enum.map(fn {{role, radius, model}, done} ->
      %{
        role: role,
        radius: radius,
        model: model,
        tasks: length(done),
        cost_per_task:
          Float.round(
            (done |> Enum.map(&(&1.data["cost_usd"] || 0)) |> Enum.sum()) / length(done),
            4
          ),
        first_pass: share(done, & &1.data["first_pass"]),
        repairs: mean(Enum.map(done, & &1.data["repairs"])),
        reviewer_findings: mean(Enum.map(done, &(&1.data["reviewer_findings"] || 0)))
      }
    end)
  end

  defp outcome_counts(overflows, closed) do
    overflows
    |> Enum.group_by(&(&1.data["apps"] |> List.wrap() |> Enum.sort() |> Enum.join(",")))
    |> Enum.map(fn {kind, list} ->
      spent =
        for o <- list,
            c <- closed,
            c.data["task"] == o.data["task"] and c.change == o.change,
            do: c.data["tokens"] || 0

      %{
        kind: if(kind == "", do: "(no app)", else: kind),
        continue: Enum.count(list, &(&1.data["outcome"] == "continue")),
        split: Enum.count(list, &(&1.data["outcome"] == "split")),
        rewrite: Enum.count(list, &(&1.data["outcome"] == "rewrite")),
        kept_tokens: list |> Enum.map(&(&1.data["kept_tokens"] || 0)) |> Enum.sum(),
        spent_tokens: Enum.sum(spent)
      }
    end)
  end

  defp rules(m) do
    r = m.recent
    rules = []

    rules =
      if r.restarts_ran > 0 and
           r.restarts_converged / r.restarts_ran < 0.2,
         do: [
           "restart rarely pays: #{r.restarts_converged} of #{r.restarts_ran} restarts converged"
           | rules
         ],
         else: rules

    rules =
      if r.one.sessions >= 5 and r.more.sessions >= 5 and
           ((r.more.tokens_per_task || 0) > (r.one.tokens_per_task || 0) or
              (r.one.first_pass || 0) - (r.more.first_pass || 0) > 0.10),
         do: [
           "batching does not pay: #{r.more.tokens_per_task} tokens per closed task in multi-task sessions against #{r.one.tokens_per_task} in one-task sessions, first-pass #{pct(r.more.first_pass)} against #{pct(r.one.first_pass)}"
           | rules
         ],
         else: rules

    rules = rule_arms(m.arms, rules)

    Map.put(m, :rules, Enum.reverse(rules))
  end

  # `coding-loop/FR-350`: each rule arm at 6 sessions and 10 closed tasks,
  # and the affinity arm dearer per closed task or more than 10 points
  # lower at first pass.
  defp rule_arms(arms, rules) do
    overlap = Enum.find(arms, &(&1.arm == "overlap"))
    affinity = Enum.find(arms, &(&1.arm == "affinity"))

    if overlap && affinity && worse?(affinity, overlap),
      do: [
        "affinity batching does not pay: #{affinity.tokens_per_task} tokens per closed task in affinity sessions against #{overlap.tokens_per_task} in overlap sessions, first-pass #{pct(affinity.first_pass)} against #{pct(overlap.first_pass)}; set loop: [batch_rule: :overlap]"
        | rules
      ],
      else: rules
  end

  defp worse?(affinity, overlap) do
    Enum.all?([overlap, affinity], &(&1.sessions >= 6 and &1.closed >= 10)) and
      ((affinity.tokens_per_task || 0) > (overlap.tokens_per_task || 0) or
         (overlap.first_pass || 0) - (affinity.first_pass || 0) > 0.10)
  end

  defp share([], _fun), do: nil
  defp share(list, fun), do: Enum.count(list, fun) / length(list)

  defp mean([]), do: nil
  defp mean(list), do: Enum.sum(Enum.map(list, &(&1 || 0))) / length(list)

  defp pct(nil), do: "n/a"
  defp pct(x), do: "#{round(x * 100)}%"

  defp mark(true), do: ""
  defp mark(_), do: " (incomplete)"

  defp skipped_lines([]), do: []

  defp skipped_lines(skipped),
    do: ["", "Skipped:" | Enum.map(skipped, &"  #{&1.change} #{&1.task}: #{&1.reason}")]

  # `coding-loop/FR-326`: a crashed loop's outcome carries its class.
  defp outcome(%{outcome: :failed, id: id}, m) do
    case Map.get(m, :crashes, %{})[id] do
      "platform" -> "failed (platform crash)"
      _ -> "failed"
    end
  end

  defp outcome(%{outcome: nil, id: id}, m) do
    if MapSet.member?(Map.get(m, :slot_waiting, MapSet.new()), id),
      do: "waiting for a slot",
      else: "running" <> Map.get(Map.get(m, :turns_waiting, %{}), id, "")
  end

  defp outcome(loop, _m), do: loop.outcome

  defp plain_run(%{outcome: nil, id: id}, %{watched: watched}) do
    if id in watched, do: "", else: " (plain run)"
  end

  defp plain_run(_loop, _m), do: ""

  @doc "The report's text."
  @spec format([struct()], [struct()], map()) :: String.t()
  def format(loops, runs, m) do
    r = m.recent

    lines =
      ["Runs:"] ++
        Enum.flat_map(loops, fn loop ->
          [
            "  loop #{short(loop.id)} #{Enum.join(loop.changes, ", ")}: #{outcome(loop, m)}" <>
              plain_run(loop, m) <> stopped_by(Map.get(m, :stops, %{})[loop.id])
          ] ++
            for run <- runs, run.loop_id == loop.id do
              ask = if run.ask, do: " - #{run.ask}", else: ""
              "    run #{short(run.id)} #{run.change} #{run.task}: #{run.state}#{ask}"
            end
        end) ++
        skipped_lines(m.skipped) ++
        ["", "Per change (per closed task):"] ++
        Enum.map(m.changes, fn c ->
          "  #{c.change} (loop #{short(c.loop_id)}): #{c.closed} closed, #{c.tokens} tokens (input #{c.input}, cache-creation #{c.cache_creation}, cache-read #{c.cache_read}, output #{c.output}), $#{c.cost_usd}, #{c.wall_ms} ms, ramp-up #{c.ramp}#{mark(c.complete)}"
        end) ++
        ["", "Coder sessions:"] ++
        Enum.map(m.sessions, fn s ->
          left = if s.budget, do: ", budget #{s.budget}, #{s.budget - s.peak} left", else: ""
          start = if s.start, do: "start #{s.start}, ", else: ""

          "  #{s.id}: #{s.closed} closed #{inspect(s.tasks)}, ramp-up #{s.ramp} re-read, cache-read #{pct(s.cache_read_share)}, #{s.tokens_per_task || "n/a"} tokens per closed task, #{start}peak #{s.peak}#{left}#{mark(s.complete)}"
        end) ++
        [
          "",
          "Last #{r.tasks} closed tasks#{mark(r.complete)}:",
          "  first check passed: #{pct(r.first_pass)}; repair rounds per task: #{fmt(r.repairs)}; restarts: #{r.restarts_ran} ran, #{r.restarts_converged} converged",
          "  one-task sessions: #{r.one.sessions}, #{r.one.tokens_per_task || "n/a"} tokens and #{r.one.ramp_per_task || "n/a"} ramp-up per closed task, first-pass #{pct(r.one.first_pass)}",
          "  multi-task sessions: #{r.more.sessions}, #{r.more.tokens_per_task || "n/a"} tokens and #{r.more.ramp_per_task || "n/a"} ramp-up per closed task, first-pass #{pct(r.more.first_pass)}"
        ] ++
        Enum.map(m.recent.tiers, fn t ->
          "  tier #{t.role} #{t.radius} #{t.model}: $#{t.cost_per_task} per closed task, first-pass #{pct(t.first_pass)}, repair rounds #{fmt(t.repairs)}, reviewer findings #{fmt(t.reviewer_findings)}"
        end) ++
        arm_lines(m.arms) ++
        ["", "Overflows:"] ++
        Enum.map(m.overflows, fn o ->
          "  #{o["task"]}: #{o["kind"]}, estimate #{o["estimate"] || "none"}, actual #{o["size"]}, #{o["outcome"]}"
        end) ++
        Enum.map(m.outcomes, fn o ->
          "  #{o.kind}: #{o.continue} continue, #{o.split} split, #{o.rewrite} rewrite; kept #{o.kept_tokens} tokens, spent #{o.spent_tokens} until closed"
        end) ++
        if(m.rules == [],
          do: [],
          else: ["", "Removal rules tripped:" | Enum.map(m.rules, &"  #{&1}")]
        )

    Enum.join(lines, "\n") <> "\n"
  end

  defp arm_lines([]), do: []

  defp arm_lines(arms) do
    small = for a <- arms, a.closed < 10, do: "arm #{a.arm} has #{a.closed} closed tasks"

    ["", "Batch arms (closed tasks per arm):"] ++
      Enum.map(arms, fn a ->
        "  #{a.arm}: #{a.closed} closed, #{a.tokens} tokens and $#{a.cost} per closed task, first-pass #{pct(a.first_pass)}, repair rounds #{fmt(a.repairs)}, #{a.sessions} sessions, #{a.ramp_per_task || "n/a"} ramp-up per closed task"
      end) ++
      if(small == [],
        do: [],
        else: ["  #{Enum.join(small, "; ")}: the comparison is not yet meaningful below 10"]
      )
  end

  defp fmt(nil), do: "n/a"
  defp fmt(x), do: :erlang.float_to_binary(x / 1, decimals: 2)

  defp short(id), do: String.slice(id, 0, 8)
end
