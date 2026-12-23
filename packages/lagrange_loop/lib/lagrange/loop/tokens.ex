defmodule Lagrange.Loop.Tokens do
  @moduledoc """
  The loop's token metrics (`coding-loop/FR-2107` to `coding-loop/FR-2111`),
  read from the `turn` events and the limit holds of the loop database: sums
  per day, account, role and model, each account's limit windows with a
  run-out forecast learned from its own hits and readings and replayed against
  them, cache affinity and prefix breaks, the health findings, the daily
  `tokens_day` row and the brief's token line.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Hold, TaskRun}

  @hour 3600
  @day 86_400
  @windows %{"five_hour" => 5 * @hour, "seven_day" => 7 * @day}
  @rate_span %{"five_hour" => @hour, "seven_day" => @day}
  @lookback 14 * @day
  @ttl @hour
  @prefix_share 0.9
  @min_utilization 0.1
  @limits [
    tokens_read_share: 0.9,
    tokens_read_calls: 10,
    tokens_task_growth: 1.3,
    tokens_task_closed: 3
  ]

  @typedoc "Turns, limit holds and the times of `closed` and `landed` events."
  @type data :: %{
          optional(:closed) => [DateTime.t()],
          optional(:landed) => [DateTime.t()],
          optional(:tasks) => [map()],
          turns: [map()],
          holds: [map()]
        }

  @doc "The bounds of the findings, each overridable by `opts[:limits]`."
  @spec limits() :: keyword()
  def limits, do: @limits

  @doc """
  The records the report of `[from, to)` reads: the turns and limit holds since
  far enough before `from` to learn a capacity, and the `closed` and `landed`
  times inside the span.
  """
  @spec load(DateTime.t(), DateTime.t()) :: data()
  def load(from, to) do
    since = DateTime.add(from, -(@lookback + @windows["seven_day"]))

    events =
      Event
      |> Ash.Query.filter(
        kind in ["turn", "closed", "landed", "check_failed"] and inserted_at >= ^since
      )
      |> Ash.Query.filter(inserted_at < ^to)
      |> Ash.Query.sort(seq: :asc)
      |> Ash.read!()

    times = fn kind ->
      for e <- events, e.kind == kind, not before?(e.inserted_at, from), do: e.inserted_at
    end

    %{
      turns: for(e <- events, e.kind == "turn", do: turn(e)),
      holds: holds(since),
      closed: times.("closed"),
      landed: times.("landed"),
      tasks: closed_tasks(events, from)
    }
  end

  defp closed_tasks(events, from) do
    failed =
      for(
        e <- events,
        e.kind == "check_failed",
        do: {e.repo_root, e.change, e.task || e.data["task"]}
      )
      |> Enum.frequencies()

    for e <- events, e.kind == "closed", not before?(e.inserted_at, from) do
      key = {e.repo_root, e.change, e.data["task"] || e.task}
      %{key: key, at: e.inserted_at, failed: Map.get(failed, key, 0)}
    end
  end

  defp turn(e) do
    d = e.data

    %{
      at: e.inserted_at,
      account: d["account"],
      role: d["role"],
      model: d["model"],
      tier: d["tier"],
      start_tier: d["start_tier"] || d["tier"],
      cost: d["cost"] || d["cost_usd"],
      cost_unpriced: d["cost_unpriced_tokens"] || 0,
      cost_gap: d["cost_gap"],
      scout: scout(d),
      repo: e.repo_root,
      change: e.change,
      task: d["task"] || e.task,
      new_session: d["new_session"] == true,
      usage_reported: d["usage_reported"] != false,
      calls: d["calls"],
      input: d["input"] || 0,
      cache_creation: d["cache_creation"] || 0,
      cache_write_5m: d["cache_write_5m"] || 0,
      cache_write_1h: d["cache_write_1h"] || 0,
      cache_read: d["cache_read"] || 0,
      output: d["output"] || 0,
      weighted: d["weighted"] || 0,
      peak: d["turn_peak"] || 0,
      first_read: d["first_read"],
      readings: d["readings"] || []
    }
  end

  defp holds(since) do
    for h <- Hold |> Ash.Query.filter(inserted_at >= ^since) |> Ash.read!(),
        "limit:" <> account <- [h.target] do
      %{
        account: account,
        reason: h.reason,
        at: h.inserted_at,
        until: until(h),
        lifted: h.lifted_at
      }
    end
  end

  defp until(%{lifts: "itself at " <> iso} = hold) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _} -> at
      _ -> hold.until
    end
  end

  defp until(hold), do: hold.until

  @doc """
  The report of `data` over `[from, to)`: `rows`, `days`, `windows`,
  `affinity`, `breaks` and `top`, each a list of string-keyed maps.
  """
  @spec report(data(), DateTime.t(), DateTime.t()) :: map()
  def report(data, from, to) do
    turns = Enum.filter(data.turns, &inside?(&1.at, from, to))

    %{
      "rows" => rows(turns),
      "days" => days(turns, data, from, to),
      "windows" => windows(data, turns, from, to),
      "affinity" => affinity(data.turns, from, to),
      "breaks" => breaks(data.turns, from, to),
      "tiers" => tiers(data.turns, Map.get(data, :tasks, []), from, to),
      "gaps" => gaps(turns),
      "top" => top(turns)
    }
  end

  defp rows(turns) do
    (turns ++ scout_turns(turns))
    |> Enum.group_by(&{day(&1.at), &1.account, &1.role, &1.model, Map.get(&1, :tier)})
    |> Enum.sort()
    |> Enum.map(fn {{day, account, role, model, tier}, group} ->
      Map.merge(
        %{"day" => day, "account" => account, "role" => role, "model" => model, "tier" => tier},
        sums(group)
      )
    end)
  end

  # `coding-loop/FR-2161`: a turn's scout calls as a turn of role `scout`, the
  # rows' model the scout's (the model of its calls is not in the event).
  defp scout_turns(turns) do
    for t <- turns, s = Map.get(t, :scout), s != nil do
      Map.merge(t, %{
        role: "scout",
        model: "scout",
        tier: nil,
        calls: s.calls,
        input: s.input,
        cache_creation: s.cache_creation,
        cache_write_5m: s.cache_write_5m,
        cache_write_1h: s.cache_write_1h,
        cache_read: s.cache_read,
        output: s.output,
        weighted: s.weighted,
        peak: 0,
        first_read: nil,
        scout_over_100k: s.over_100k,
        scout: nil
      })
    end
  end

  defp scout(d) do
    if (d["scout_calls"] || 0) > 0 do
      %{
        calls: d["scout_calls"],
        input: d["scout_input"] || 0,
        cache_creation: d["scout_cache_creation"] || 0,
        cache_write_5m: d["scout_cache_write_5m"] || 0,
        cache_write_1h: d["scout_cache_write_1h"] || 0,
        cache_read: d["scout_cache_read"] || 0,
        output: d["scout_output"] || 0,
        weighted: d["scout_weighted"] || 0,
        over_100k: d["scout_over_100k"] || 0
      }
    end
  end

  defp sums(turns) do
    sum = fn key -> turns |> Enum.map(&(Map.get(&1, key) || 0)) |> Enum.sum() end
    {input, write, read} = {sum.(:input), sum.(:cache_creation), sum.(:cache_read)}
    counted = Enum.filter(turns, &(is_integer(&1.calls) and &1.calls > 0))
    calls = counted |> Enum.map(& &1.calls) |> Enum.sum()
    context = counted |> Enum.map(&(&1.input + &1.cache_creation + &1.cache_read)) |> Enum.sum()

    %{
      "turns" => length(turns),
      "calls" => calls,
      "input" => input,
      "cache_write" => write,
      "cache_write_5m" => sum.(:cache_write_5m),
      "cache_write_1h" => sum.(:cache_write_1h),
      "cache_read" => read,
      "output" => sum.(:output),
      "weighted" => sum.(:weighted),
      "scout_over_100k" => sum.(:scout_over_100k),
      "peak" => turns |> Enum.map(& &1.peak) |> Enum.max(fn -> 0 end),
      "read_share" => share(read, input + write + read),
      "context_per_call" => if(calls > 0, do: round(context / calls))
    }
  end

  defp days(turns, data, from, to) do
    by_day = Enum.group_by(turns, &day(&1.at))
    closed = count_by_day(Map.get(data, :closed, []), from, to)
    landed = count_by_day(Map.get(data, :landed, []), from, to)

    (Map.keys(by_day) ++ Map.keys(closed) ++ Map.keys(landed))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(fn day ->
      group = Map.get(by_day, day, [])
      totals(group, Map.get(closed, day, 0), Map.get(landed, day, 0)) |> Map.put("day", day)
    end)
  end

  defp totals(turns, closed, landed) do
    s = sums(turns)

    cost =
      turns
      |> Enum.map(&(Map.get(&1, :cost) || 0))
      |> Enum.sum()
      |> Kernel.*(1.0)
      |> Float.round(4)

    Map.take(s, ~w(turns calls input cache_write cache_write_5m cache_write_1h cache_read output
                 weighted read_share context_per_call))
    |> Map.merge(%{
      "cost" => cost,
      "cost_per_closed" => cost_per(cost, closed),
      "unpriced_tokens" => turns |> Enum.map(&Map.get(&1, :cost_unpriced, 0)) |> Enum.sum(),
      "no_usage" => Enum.count(turns, &(not &1.usage_reported)),
      "closed" => closed,
      "landed" => landed,
      "per_closed" => per(s["weighted"], closed),
      "per_landed" => per(s["weighted"], landed)
    })
  end

  @tier_window 20

  # `coding-loop/FR-2159`: per start tier, its last 20 closed tasks: coder tokens and cost
  # per task, the first-pass share and the tasks that moved up a tier. A task with a brief turn
  # (`coding-loop/FR-2164`) is shown apart under the tier `brief`, its brief tokens counted there.
  defp tiers(turns, tasks, from, to) do
    by_task = Enum.group_by(turns, &{&1.repo, &1.change, &1.task})

    tasks
    |> Enum.filter(&inside?(&1.at, from, to))
    |> Enum.uniq_by(& &1.key)
    |> Enum.group_by(&start_tier(Map.get(by_task, &1.key, [])))
    |> Enum.sort()
    |> Enum.map(fn {tier, closed} ->
      closed = closed |> Enum.sort_by(& &1.at, DateTime) |> Enum.take(-@tier_window)

      coder =
        for t <- closed, c <- Map.get(by_task, t.key, []), c.role in ["coder", "brief"], do: c

      costs = for c <- coder, is_number(Map.get(c, :cost)), do: c.cost
      n = length(closed)

      %{
        "tier" => tier,
        "closed" => n,
        "per_closed" => per(Enum.sum(Enum.map(coder, & &1.weighted)), n),
        "cost_per_closed" => if(costs != [], do: Float.round(Enum.sum(costs) / n, 4)),
        "first_pass" => share(Enum.count(closed, &(&1.failed == 0)), n),
        "escalations" => Enum.count(closed, &escalated?(Map.get(by_task, &1.key, [])))
      }
    end)
  end

  defp start_tier(turns) do
    if Enum.any?(turns, &(&1.role == "brief")), do: "brief", else: first_tier(turns)
  end

  defp first_tier(turns) do
    case Enum.sort_by(turns, & &1.at, DateTime) do
      [first | _] -> Map.get(first, :start_tier) || "untiered"
      [] -> "untiered"
    end
  end

  defp escalated?(turns) do
    coder = turns |> Enum.filter(&(&1.role == "coder")) |> Enum.sort_by(& &1.at, DateTime)

    start =
      case {start_tier(turns), coder} do
        {"brief", [first | _]} -> Map.get(first, :tier)
        {start, _} -> start
      end

    Enum.any?(turns, &(&1.role == "coder" and Map.get(&1, :tier) not in [nil, start]))
  end

  defp count_by_day(times, from, to),
    do: times |> Enum.filter(&inside?(&1, from, to)) |> Enum.frequencies_by(&day/1)

  defp cost_per(_cost, 0), do: nil
  defp cost_per(cost, n), do: Float.round(cost / n, 4)

  # `coding-loop/FR-2167`: the turns whose computed cost differs from the CLI's
  # by more than 5%, and their share of all turns.
  defp gaps(turns) do
    gaps =
      for t <- turns, is_map(Map.get(t, :cost_gap)) do
        %{
          "at" => DateTime.to_iso8601(t.at),
          "account" => t.account,
          "repo" => t.repo,
          "change" => t.change,
          "task" => t.task,
          "computed" => t.cost_gap["computed"],
          "cli" => t.cost_gap["cli"]
        }
      end

    %{"turns" => gaps, "share" => share(length(gaps), length(turns))}
  end

  defp per(_tokens, 0), do: nil
  defp per(tokens, n), do: round(tokens / n)

  defp top(turns) do
    turns
    |> Enum.sort_by(&(-&1.weighted))
    |> Enum.take(10)
    |> Enum.map(fn t ->
      %{
        "at" => iso(t.at),
        "change" => t.change,
        "task" => t.task,
        "account" => t.account,
        "role" => t.role,
        "model" => t.model,
        "calls" => t.calls,
        "peak" => t.peak,
        "weighted" => t.weighted
      }
    end)
  end

  @doc """
  The limit hits of `holds`: each hold placed for a refusal (`quota` or
  `rate_limit`, `coding-loop/FR-013`) with its window, its time and its reset. A hold on
  `<account>@<family>` is a hit of that account's `seven_day_<family>` window
  (`coding-loop/FR-2168`).
  """
  @spec hits([map()]) :: [map()]
  def hits(holds) do
    for h <- holds,
        [_, kind] <- [Regex.run(~r/^(quota|rate_limit) refused/, h.reason || "")],
        [account | family] = String.split(h.account, "@", parts: 2) do
      window =
        cond do
          kind != "quota" -> "five_hour"
          family != [] -> "seven_day_" <> hd(family)
          true -> "seven_day"
        end

      ends = if h[:lifted], do: Enum.min([h.until, h.lifted], DateTime), else: h.until
      %{account: account, window: window, at: h.at, until: h.until, ends: ends}
    end
  end

  defp windows(data, turns, from, to) do
    hits = hits(data.holds)
    inside = Enum.filter(hits, &inside?(&1.at, from, to))

    accounts =
      (Enum.map(turns, & &1.account) ++ Enum.map(inside, & &1.account)) |> Enum.reject(&is_nil/1)

    for account <- accounts |> Enum.uniq() |> Enum.sort(),
        window <-
          [
            "five_hour",
            "seven_day"
            | hits
              |> Enum.filter(&(&1.account == account))
              |> Enum.map(& &1.window)
              |> Enum.uniq()
          ]
          |> Enum.uniq() do
      mine = Enum.filter(hits, &(&1.account == account and &1.window == window))
      in_span = Enum.filter(mine, &inside?(&1.at, from, to))
      replays = Enum.map(in_span, &replay(data, &1))
      errors = Enum.flat_map(replays, & &1)

      days =
        for day <- span_days(from, to),
            {d0, d1} =
              {max_dt(day_start(day), from), min_dt(DateTime.add(day_start(day), @day), to)},
            n = Enum.count(in_span, &(day(&1.at) == day)),
            m = held(mine, d0, d1),
            n > 0 or m > 0,
            do: %{"day" => day, "hits" => n, "held_minutes" => m}

      %{
        "account" => account,
        "window" => window,
        "days" => days,
        "hits" => length(in_span),
        "held_minutes" => held(mine, from, to),
        "forecasts" => length(errors),
        "error_minutes" => median(errors),
        "unforecast" => Enum.count(replays, &(&1 == [])),
        "now" => forecast(data, account, window, to)
      }
    end
  end

  # The minutes of the union of the hits' holds inside [from, to).
  defp held(hits, from, to) do
    hits
    |> Enum.filter(& &1.ends)
    |> Enum.map(&{max_dt(&1.at, from), min_dt(&1.ends, to)})
    |> Enum.filter(fn {a, b} -> DateTime.compare(a, b) == :lt end)
    |> Enum.sort_by(&DateTime.to_unix(elem(&1, 0)))
    |> Enum.reduce([], fn
      {a, b}, [{pa, pb} | rest] = acc ->
        if DateTime.compare(a, pb) == :gt, do: [{a, b} | acc], else: [{pa, max_dt(pb, b)} | rest]

      span, [] ->
        [span]
    end)
    |> Enum.map(fn {a, b} -> DateTime.diff(b, a) end)
    |> Enum.sum()
    |> div(60)
  end

  # The absolute minutes between each hourly forecast of the hit's window
  # before the hit and the hit.
  defp window_s(window), do: @windows[base_window(window)]

  defp base_window("seven_day_" <> _family), do: "seven_day"
  defp base_window(window), do: window

  defp replay(data, hit) do
    first = hit.at |> DateTime.add(-window_s(hit.window)) |> ceil_hour()

    first
    |> Stream.iterate(&DateTime.add(&1, @hour))
    |> Enum.take_while(&before?(&1, hit.at))
    |> Enum.flat_map(fn h ->
      case forecast(data, hit.account, hit.window, h) do
        %{"exhausts_at" => nil} ->
          []

        %{"exhausts_at" => at} ->
          {:ok, exhausts, _} = DateTime.from_iso8601(at)
          [abs(round(DateTime.diff(exhausts, hit.at) / 60))]
      end
    end)
  end

  @doc """
  The run-out forecast of `account`'s `window` at `t` from the records up to
  `t` (`coding-loop/FR-2108`): the learned `capacity`, the `used` tokens since
  the window's start, the `rate_per_hour`, `exhausts_at`, `resets_at` and
  whether the run-out is before the reset (`short`).
  """
  @spec forecast(data(), String.t(), String.t(), DateTime.t()) :: map()
  def forecast(data, account, window, t) do
    len = window_s(window)
    turns = Enum.filter(data.turns, &(&1.account == account and not after?(&1.at, t)))

    hits =
      data.holds
      |> hits()
      |> Enum.filter(&(&1.account == account and &1.window == window and not after?(&1.at, t)))

    reset = reset(turns, hits, window, t)
    start = DateTime.add(reset || t, -len)
    used = tokens(turns, start, t)
    span = @rate_span[base_window(window)]
    rate = round(tokens(turns, DateTime.add(t, 1 - span), t) * @hour / span)
    capacity = capacity(turns, hits, window, t)

    exhausts =
      cond do
        is_nil(capacity) -> nil
        used >= capacity -> t
        rate > 0 -> DateTime.add(t, round((capacity - used) / rate * @hour))
        true -> nil
      end

    %{
      "account" => account,
      "window" => window,
      "capacity" => capacity,
      "used" => used,
      "rate_per_hour" => rate,
      "exhausts_at" => exhausts && iso(exhausts),
      "resets_at" => reset && iso(reset),
      "short" => exhausts != nil and reset != nil and before?(exhausts, reset)
    }
  end

  defp reset(turns, hits, window, t) do
    readings =
      for x <- turns,
          r <- x.readings,
          r["window"] == window,
          is_integer(r["resets_at"]),
          do: DateTime.from_unix!(r["resets_at"])

    (readings ++ Enum.map(hits, & &1.until))
    |> Enum.reject(&is_nil/1)
    |> Enum.filter(&after?(&1, t))
    |> Enum.max(DateTime, fn -> nil end)
  end

  # Median over the lookback of the hits' window tokens and the readings'
  # tokens scaled by their utilization.
  defp capacity(turns, hits, window, t) do
    len = window_s(window)
    since = DateTime.add(t, -@lookback)

    from_hits =
      for h <- hits,
          h.until,
          not before?(h.at, since),
          do: tokens(turns, DateTime.add(h.until, -len), h.at)

    from_readings =
      for x <- turns,
          not before?(x.at, since),
          r <- x.readings,
          r["window"] == window,
          is_number(r["utilization"]) and r["utilization"] >= @min_utilization,
          is_integer(r["resets_at"]) do
        {r["resets_at"], r["utilization"], x.at}
      end
      |> Enum.group_by(&elem(&1, 0))
      |> Enum.map(fn {reset, readings} ->
        {_, u, at} = Enum.max_by(readings, &elem(&1, 1))
        round(tokens(turns, DateTime.add(DateTime.from_unix!(reset), -len), at) / u)
      end)

    median(Enum.filter(from_hits ++ from_readings, &(&1 > 0)))
  end

  defp tokens(turns, from, to),
    do:
      for(x <- turns, not before?(x.at, from), not after?(x.at, to), do: x.weighted) |> Enum.sum()

  defp affinity(all, from, to) do
    all
    |> Enum.filter(& &1.change)
    |> Enum.group_by(& &1.change)
    |> Enum.flat_map(fn {_change, turns} ->
      turns
      |> Enum.sort_by(&DateTime.to_unix(&1.at, :microsecond))
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.filter(fn [prev, cur] -> inside?(cur.at, from, to) and warm?(prev, cur) end)
      |> Enum.map(fn [prev, cur] -> {day(cur.at), prev.account == cur.account} end)
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.sort()
    |> Enum.map(fn {day, flags} ->
      affine = Enum.count(flags, & &1)

      %{
        "day" => day,
        "warm" => length(flags),
        "affine" => affine,
        "share" => share(affine, length(flags))
      }
    end)
  end

  defp warm?(prev, cur), do: DateTime.diff(cur.at, prev.at) <= @ttl

  defp breaks(all, from, to) do
    all
    |> Enum.filter(&(&1.new_session and is_integer(&1.first_read)))
    |> Enum.group_by(& &1.repo)
    |> Enum.flat_map(fn {repo, turns} ->
      sorted = Enum.sort_by(turns, &DateTime.to_unix(&1.at, :microsecond))

      warm =
        for {cur, i} <- Enum.with_index(sorted),
            inside?(cur.at, from, to),
            Enum.any?(Enum.take(sorted, i), &(&1.account == cur.account and warm?(&1, cur))),
            do: cur

      prefix = warm |> Enum.map(& &1.first_read) |> median()

      for t <- warm, prefix, t.first_read < @prefix_share * prefix do
        %{
          "at" => iso(t.at),
          "repo" => repo,
          "account" => t.account,
          "change" => t.change,
          "task" => t.task,
          "first_read" => t.first_read,
          "prefix" => prefix
        }
      end
    end)
  end

  @doc """
  The report as the lines `metrics --tokens` prints; the turns with a cost
  gap one by one only with `gaps: true` (`coding-loop/FR-12245`).
  """
  @spec lines(map(), keyword()) :: [String.t()]
  def lines(report, opts \\ []) do
    rows =
      for r <- report["rows"] do
        "#{r["day"]}  #{r["account"] || "-"}  #{r["role"]}  #{r["model"]}  turns #{r["turns"]}  calls #{r["calls"]}  " <>
          "input #{r["input"]}  write #{r["cache_write"]} (5m #{r["cache_write_5m"]}, 1h #{r["cache_write_1h"]})  " <>
          "read #{r["cache_read"]}  output #{r["output"]}  read share #{percent(r["read_share"])}  " <>
          "context/call #{r["context_per_call"] || "n/a"}  peak #{r["peak"]}#{if r["role"] == "scout", do: "  calls over 100K #{r["scout_over_100k"]}"}#{if r["tier"], do: "  tier #{r["tier"]}"}"
      end

    days =
      for d <- report["days"] do
        "#{d["day"]}  turns #{d["turns"]}  no usage #{d["no_usage"]}  weighted #{d["weighted"]}  " <>
          "read share #{percent(d["read_share"])}  context/call #{d["context_per_call"] || "n/a"}  " <>
          "per closed task #{d["per_closed"] || "n/a"} (#{d["closed"]})  cost #{d["cost"]} (#{d["cost_per_closed"] || "n/a"} per closed task, unpriced tokens #{d["unpriced_tokens"]})  per landed commit #{d["per_landed"] || "n/a"} (#{d["landed"]})"
      end

    windows =
      for w <- report["windows"] do
        f = w["now"]

        "window #{w["account"]} #{w["window"]}  hits #{w["hits"]}  held #{w["held_minutes"]} min  " <>
          "forecast error #{if w["error_minutes"], do: "#{w["error_minutes"]} min", else: "n/a"} over #{w["forecasts"]}, " <>
          "unforecast #{w["unforecast"]}  now: " <> now_line(f)
      end

    affinity =
      for a <- report["affinity"],
          do:
            "affinity #{a["day"]}  #{percent(a["share"])} of #{a["warm"]} warm turns on their change's account"

    breaks =
      for b <- report["breaks"],
          do:
            "prefix break #{b["at"]}  #{b["repo"]}  #{b["account"]}  #{b["change"]} #{b["task"]}  read #{b["first_read"]} of #{b["prefix"]}"

    tiers =
      for t <- Map.get(report, "tiers", []),
          do:
            "tier #{t["tier"]}  closed #{t["closed"]}  per closed task #{t["per_closed"] || "n/a"}  " <>
              "cost per closed task #{t["cost_per_closed"] || "n/a"}  first pass #{percent(t["first_pass"])}  " <>
              "escalations #{t["escalations"]}"

    top =
      for t <- report["top"],
          do:
            "top #{t["weighted"]}  #{t["change"] || "-"} #{t["task"] || "-"}  #{t["account"] || "-"}  #{t["role"]}  calls #{t["calls"] || "n/a"}  peak #{t["peak"]}"

    gaps =
      for g <- (opts[:gaps] && get_in(report, ["gaps", "turns"])) || [],
          do:
            "cost gap #{g["at"]}  #{g["repo"]}  #{g["change"]} #{g["task"]}  computed #{g["computed"]}  cli #{g["cli"]}"

    rows ++
      days ++ tiers ++ gaps ++ gap_summary(report["gaps"]) ++ windows ++ affinity ++ breaks ++ top
  end

  defp gap_summary(%{"turns" => turns, "share" => share}) when share != nil do
    largest =
      turns
      |> Enum.sort_by(&(-abs(&1["computed"] - &1["cli"])))
      |> Enum.take(3)
      |> Enum.map_join(
        "; ",
        &"#{&1["change"]} #{&1["task"]} computed #{&1["computed"]} cli #{&1["cli"]}"
      )

    all =
      if turns == [],
        do: "",
        else: "; largest: #{largest}; all: mix lagrange.loop metrics --tokens --gaps"

    ["cost gaps #{length(turns)}, #{percent(share)} of turns#{all}"]
  end

  defp gap_summary(_gaps), do: []

  defp now_line(%{"capacity" => nil}), do: "no capacity"

  defp now_line(f),
    do:
      "used #{f["used"]} of #{f["capacity"]}, #{f["rate_per_hour"]}/h, runs out #{f["exhausts_at"] || "n/a"}, " <>
        "resets #{f["resets_at"] || "n/a"}#{if f["short"], do: " (before the reset)"}"

  @doc """
  The health findings (`coding-loop/FR-2110`): `tokens:runout:ACCOUNT:WINDOW`,
  `tokens:cache-read` and `tokens:per-task`. Options: `:now`, `:limits`,
  `:data` (default `load/2` of the last two days) and `:running` (whether a
  task run is running, default read from the loop database).
  """
  @spec findings(keyword()) :: [map()]
  def findings(opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    limits = Keyword.merge(@limits, opts[:limits] || [])
    data = opts[:data] || load(DateTime.add(now, -2 * @day), DateTime.add(now, 1))
    running = Keyword.get_lazy(opts, :running, &running?/0)
    runout(data, now, running) ++ read_share(data, now, limits) ++ per_task(data, now, limits)
  end

  defp running? do
    TaskRun |> Ash.Query.filter(state == :running) |> Ash.exists?()
  end

  defp runout(_data, _now, false), do: []

  defp runout(data, now, true) do
    accounts =
      for t <- data.turns,
          inside?(t.at, DateTime.add(now, -7 * @day), DateTime.add(now, 1)),
          t.account,
          uniq: true,
          do: t.account

    for account <- Enum.sort(accounts),
        window <- ["five_hour", "seven_day"],
        %{"short" => true} = f <- [forecast(data, account, window, now)] do
      %{
        key: "tokens:runout:#{account}:#{window}",
        cause:
          "#{account} is forecast to run out of its #{window} window at #{f["exhausts_at"]}, before its reset at #{f["resets_at"]} " <>
            "(used #{f["used"]} of a learned #{f["capacity"]}, #{f["rate_per_hour"]} an hour), while a task runs",
        evidence: "mix lagrange.loop metrics --tokens",
        act:
          "nothing is held: expect the account's turns to wait at the limit; add an account or move work if the wait matters"
      }
    end
  end

  defp read_share(data, now, limits) do
    hour =
      Enum.filter(data.turns, &inside?(&1.at, DateTime.add(now, 1 - @hour), DateTime.add(now, 1)))

    s = sums(hour)

    if s["calls"] >= limits[:tokens_read_calls] and s["read_share"] != nil and
         s["read_share"] < limits[:tokens_read_share] do
      [
        %{
          key: "tokens:cache-read",
          cause:
            "the last hour's cache-read share is #{percent(s["read_share"])} over #{s["calls"]} calls, " <>
              "under #{percent(limits[:tokens_read_share])}",
          evidence: "mix lagrange.loop metrics --tokens",
          act:
            "read the prefix breaks and the affinity line: a changed prompt head or turns moved between accounts"
        }
      ]
    else
      []
    end
  end

  defp per_task(data, now, limits) do
    later = DateTime.add(now, 1)
    {a, b} = {DateTime.add(later, -@day), DateTime.add(later, -2 * @day)}
    this = task_cost(data, a, later)
    before = task_cost(data, b, a)
    min = limits[:tokens_task_closed]

    with {tokens, n} when n >= min <- this,
         {earlier, m} when m >= min and earlier > 0 <- before,
         true <- tokens / n >= limits[:tokens_task_growth] * (earlier / m) do
      [
        %{
          key: "tokens:per-task",
          cause:
            "tokens per closed task rose from #{round(earlier / m)} to #{round(tokens / n)} day on day " <>
              "(#{n} and #{m} closed tasks)",
          evidence: "mix lagrange.loop metrics --tokens --days 2",
          act: "read the top turns of the day for the change or role that grew"
        }
      ]
    else
      _ -> []
    end
  end

  defp task_cost(data, from, to) do
    tokens = for(t <- data.turns, inside?(t.at, from, to), do: t.weighted) |> Enum.sum()
    {tokens, Enum.count(Map.get(data, :closed, []), &inside?(&1, from, to))}
  end

  @doc """
  Records one `tokens_day` event of `repo` for the UTC day before `now`'s
  when the machine has none (`coding-loop/FR-2111`): `:recorded` or `:kept`.
  """
  @spec daily(String.t(), DateTime.t()) :: :recorded | :kept
  def daily(repo, now) do
    day = now |> DateTime.to_date() |> Date.add(-1) |> Date.to_iso8601()

    kept =
      Event
      |> Ash.Query.filter(kind == "tokens_day" and fragment("?->>'day'", data) == ^day)
      |> Ash.exists?()

    if kept do
      :kept
    else
      from = day_start(day)
      to = DateTime.add(from, @day)
      r = report(load(from, to), from, to)
      [totals | _] = Enum.filter(r["days"], &(&1["day"] == day)) ++ [%{"day" => day}]

      row =
        Map.merge(totals, %{
          "hits" => r["windows"] |> Enum.map(& &1["hits"]) |> Enum.sum(),
          "held_minutes" => r["windows"] |> Enum.map(& &1["held_minutes"]) |> Enum.sum(),
          "affinity" => Enum.find_value(r["affinity"], &(&1["day"] == day && &1["share"])),
          "breaks" => length(r["breaks"])
        })

      Ash.create!(Event, %{repo_root: repo, kind: "tokens_day", data: row}, action: :record)
      :recorded
    end
  end

  @doc """
  The brief's token line (`coding-loop/FR-2111`) over the 24 hours before
  `now`'s whole hour, so it holds within the hour. `data` defaults to `load/2`.
  """
  @spec brief_line(DateTime.t(), data() | nil) :: String.t()
  def brief_line(now, data \\ nil) do
    to = %{DateTime.truncate(now, :second) | minute: 0, second: 0}
    from = DateTime.add(to, -@day)
    data = data || load(from, to)
    turns = Enum.filter(data.turns, &inside?(&1.at, from, to))
    closed = Enum.count(Map.get(data, :closed, []), &inside?(&1, from, to))
    t = totals(turns, closed, 0)
    w = windows(data, turns, from, to)

    runout =
      w
      |> Enum.map(& &1["now"])
      |> Enum.filter(& &1["short"])
      |> Enum.sort_by(& &1["exhausts_at"])
      |> case do
        [] ->
          "none"

        [f | _] ->
          "#{f["account"]} #{f["window"]} at #{f["exhausts_at"]} before #{f["resets_at"]}"
      end

    "tokens 24h: calls #{t["calls"]}, cache read #{percent(t["read_share"])}, " <>
      "context per call #{t["context_per_call"] || "n/a"}, per closed task #{t["per_closed"] || "n/a"}; " <>
      "limits: #{w |> Enum.map(& &1["hits"]) |> Enum.sum()} hits, " <>
      "#{w |> Enum.map(& &1["held_minutes"]) |> Enum.sum()} min held; run-out: #{runout}"
  end

  defp median([]), do: nil

  defp median(list) do
    sorted = Enum.sort(list)
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid),
      else: round((Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2)
  end

  defp share(_part, 0), do: nil
  defp share(part, whole), do: Float.round(part / whole, 4)

  defp percent(nil), do: "n/a"
  defp percent(x), do: "#{Float.round(x * 100, 1)}%"

  defp day(at), do: at |> DateTime.to_date() |> Date.to_iso8601()

  defp day_start(day), do: DateTime.new!(Date.from_iso8601!(day), ~T[00:00:00], "Etc/UTC")

  defp span_days(from, to) do
    last = DateTime.add(to, -1)

    Date.range(DateTime.to_date(from), DateTime.to_date(last))
    |> Enum.map(&Date.to_iso8601/1)
  end

  defp ceil_hour(at) do
    floor = %{DateTime.truncate(at, :second) | minute: 0, second: 0}
    if DateTime.compare(floor, at) == :lt, do: DateTime.add(floor, @hour), else: floor
  end

  defp inside?(at, from, to), do: not before?(at, from) and before?(at, to)
  defp before?(a, b), do: DateTime.compare(a, b) == :lt
  defp after?(a, b), do: DateTime.compare(a, b) == :gt
  defp max_dt(a, b), do: if(after?(a, b), do: a, else: b)
  defp min_dt(a, b), do: if(before?(a, b), do: a, else: b)

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
