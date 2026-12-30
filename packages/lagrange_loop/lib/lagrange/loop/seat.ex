defmodule Lagrange.Loop.Seat do
  @moduledoc """
  A seat's target of running loops (`coding-loop/FR-561`): the profile's
  `lanes` while the load is under the bound, one less per tick while it is
  over, down to `lanes_min`, and one more per tick after 10 minutes under it.
  Each watch tick of a seat with `lanes`, or else counted at the watch's run
  limit (`coding-loop/FR-2257`), records one `seat_tick` event, which
  carries the target to the next tick. A seat below its target writes the
  rows the steward refills it on (`refill/4`, `coding-loop/FR-563`) and,
  later, one inbox item (`item/5`, `coding-loop/FR-564`); a seat coding
  under 90% of the last hour while work waits writes another
  (`busy_item/3`, `coding-loop/FR-2132`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{HostProfile, LoadAdmission}
  alias Lagrange.Loop.Store.Event

  @calm_s 600
  @kind "seat_tick"
  @per_core 2.0
  @span_s 300
  @causes ~w(no_work load hold gate_wait land_wait ask dependency claim limit)
  @below_ticks 1440
  @refill_after 10
  @alert_after 30
  @refills ~w(no_work ask dependency)
  @busy_s 3600
  @busy_share 90

  @type settings :: %{
          name: String.t(),
          lanes: pos_integer() | nil,
          lanes_min: pos_integer() | nil,
          lanes_from: String.t() | nil,
          per_core: number()
        }

  @doc "The kind of the event a watch tick records."
  @spec kind() :: String.t()
  def kind, do: @kind

  @doc """
  The seat of `profile` (or none) under the `loop:` settings `config`: its
  name, `lanes` (the profile's over the loop's, else the watch's run `limit`
  (`coding-loop/FR-2257`), nil for none; at most the profile's warm-slot pool,
  `coding-loop/FR-12463`), `lanes_from` (`"profile"`, `"loop"` or `"limit"`),
  `lanes_min` (default and at most `lanes`; the limit itself on the limit) and
  the load per core of its bound.
  """
  @spec settings(Lagrange.Loop.HostProfile.t() | nil, keyword(), pos_integer() | nil) ::
          settings()
  def settings(profile, config, limit \\ nil) do
    {lanes, from} = lanes(profile, config, limit)
    lanes = lanes && min(lanes, places(profile) || lanes)

    %{
      name: (profile && profile.name) || hostname(),
      lanes: lanes,
      lanes_from: from,
      lanes_min:
        cond do
          is_nil(lanes) -> nil
          from == "limit" -> lanes
          true -> min((profile && profile.lanes_min) || lanes, lanes)
        end,
      per_core: (profile && profile.load_per_core) || config[:load_per_core] || @per_core
    }
  end

  defp lanes(profile, config, limit) do
    cond do
      profile && profile.lanes -> {profile.lanes, "profile"}
      config[:lanes] -> {config[:lanes], "loop"}
      is_integer(limit) and limit > 0 -> {limit, "limit"}
      true -> {nil, nil}
    end
  end

  defp places(nil), do: nil

  defp places(profile) do
    size = HostProfile.pool_size(profile)
    if size > 0, do: size
  end

  @doc """
  The target the watch's start rule obeys: this tick's target, or none on a
  seat counted at the run limit, which the limit already caps with its own
  wait line (`coding-loop/FR-2257`).
  """
  @spec cap(settings(), map()) :: pos_integer() | nil
  def cap(%{lanes_from: "limit"}, _target), do: nil
  def cap(_seat, target), do: target["target"]

  @doc """
  The `seat_tick` data of one watch tick at `now`: the `target` map, the
  seat, its lanes and their source, the `running` loops and the idle slots
  by cause (`idle/1`) of `counts`, `%{running, parked, waiting}`.
  """
  @spec tick(settings(), map(), DateTime.t(), map()) :: map()
  def tick(seat, target, now, %{running: running, parked: parked, waiting: waiting}) do
    Map.merge(target, %{
      "seat" => seat.name,
      "at" => DateTime.to_iso8601(now),
      "lanes" => seat.lanes,
      "lanes_from" => seat.lanes_from,
      "running" => running,
      "idle" => idle(%{lanes: seat.lanes, running: running, parked: parked, waiting: waiting})
    })
  end

  @doc """
  Whether `reading` (as `Lagrange.Loop.HostProfile.reading/0` gives it) is over
  the bound `per_core` gives on the cores left by steal (`coding-loop/FR-523`); an unread
  load is not.
  """
  @spec over?(number(), map()) :: boolean()
  def over?(_per_core, %{load: nil}), do: false

  def over?(per_core, reading),
    do: LoadAdmission.measure(per_core, Map.merge(%{proof: false}, reading)).over

  @doc """
  The target after `prev` (the last tick's record, `%{}` for none) at `now`:
  `%{"target", "calm_since"}`, with `over` whether the load is over the bound.
  """
  @spec next(map(), settings(), boolean(), DateTime.t()) :: map()
  def next(_prev, %{lanes: nil}, _over, _now), do: %{"target" => nil, "calm_since" => nil}

  def next(prev, %{lanes: lanes, lanes_min: floor}, over, now) do
    last = (prev["target"] || lanes) |> max(floor) |> min(lanes)

    if over do
      %{"target" => max(last - 1, floor), "calm_since" => nil}
    else
      since = since(prev["calm_since"]) || now
      calm = DateTime.diff(now, since) >= @calm_s

      %{
        "target" => if(calm, do: min(last + 1, lanes), else: last),
        "calm_since" => DateTime.to_iso8601(since)
      }
    end
  end

  @doc """
  This tick's target of the seat in `root`: `next/4` over the last record,
  with `"over"`; `reader` gives the host's reading, read only when the seat
  may narrow.
  """
  @spec target(Path.t(), settings(), DateTime.t(), (-> map())) :: map()
  def target(root, seat, now, reader) do
    over =
      is_integer(seat.lanes) and seat.lanes_min < seat.lanes and over?(seat.per_core, reader.())

    root |> last() |> next(seat, over, now) |> Map.put("over", over)
  end

  @doc "The data of the seat's last `seat_tick` in `root`, `%{}` for none."
  @spec last(Path.t()) :: map()
  def last(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == @kind)
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [event] -> event.data
      [] -> %{}
    end
  end

  @doc "Records one tick of the seat in `root`."
  @spec record(Path.t(), map()) :: :ok
  def record(root, data) do
    Ash.create!(Event, %{repo_root: root, kind: @kind, data: data}, action: :record)
    :ok
  end

  @doc "The idle causes of `coding-loop/FR-562`, in the order the first that applies wins."
  @spec causes() :: [String.t()]
  def causes, do: @causes

  @doc """
  The seat in `root` below its target at `now`, over the trailing tick
  records whose `running` is under their `target`: `"seat"`, `"since"` (the
  first such record), whole `"minutes"`, the last record's empty `"slots"`
  and the `"cause"` with the most idle slot-minutes in them; nil when the
  last record is at target.
  """
  @spec below(Path.t(), DateTime.t()) :: map() | nil
  def below(root, now) do
    run =
      Event
      |> Ash.Query.filter(repo_root == ^root and kind == @kind)
      |> Ash.Query.sort(seq: :desc)
      |> Ash.Query.limit(@below_ticks)
      |> Ash.Query.select([:data])
      |> Ash.read!()
      |> Enum.map(& &1.data)
      |> Enum.take_while(&below?/1)

    with [last | _] <- run,
         %DateTime{} = from <- since(List.last(run)["at"]) do
      ends = [now | Enum.map(run, &(since(&1["at"]) || now))]

      idle =
        run
        |> Enum.zip(ends)
        |> Enum.reduce(%{}, fn {d, until}, acc ->
          span = max(min(DateTime.diff(until, since(d["at"]) || until), @span_s), 0) / 60
          weighted = Map.new(d["idle"] || %{}, fn {c, n} -> {c, n * span} end)
          Map.merge(acc, weighted, fn _c, a, b -> a + b end)
        end)

      %{
        "seat" => last["seat"],
        "since" => DateTime.to_iso8601(from),
        "minutes" => div(DateTime.diff(now, from), 60),
        "target" => last["target"],
        "slots" => last["target"] - last["running"],
        "cause" => top(idle),
        "idle_minutes" => Map.new(idle, fn {c, m} -> {c, round(m)} end)
      }
    else
      _ -> nil
    end
  end

  @doc """
  The seat's inbox item of `coding-loop/FR-564` (design D5) at `now`: once
  the seat in `root` has run below its target for `alert_after` minutes
  (`loop:` setting, default #{@alert_after}), one item keyed
  `seat-idle:<seat>` naming the top cause, the minutes and `fill/2`'s
  decision over the watch's `rows` and `waiting`, rewritten each tick while
  it stays open; closed once the seat is back at target. A refill that has
  not brought the seat to target by then counts as none that applies.
  `:open`, `:closed` or `:none`.
  """
  @spec item(Path.t(), DateTime.t(), keyword() | nil, [map()], [{String.t(), String.t()}]) ::
          :open | :closed | :none
  def item(root, now, config, rows, waiting) do
    case below(root, now) do
      nil ->
        case last(root) do
          %{"seat" => seat} -> Lagrange.Loop.Inbox.close(root, "seat-idle:#{seat}")
          _ -> :ok
        end

        :closed

      below ->
        if below["minutes"] >= ((config && config[:alert_after]) || @alert_after),
          do: open_item(root, config, below, fill(rows, waiting), holder(waiting)),
          else: :none
    end
  end

  defp open_item(root, config, below, decision, holder) do
    key = "seat-idle:#{below["seat"]}"

    reason =
      "Seat #{below["seat"]} is #{below["slots"]} below its target of #{below["target"]} " <>
        "for #{below["minutes"]} minutes, mostly #{below["cause"]} " <>
        "(#{below["idle_minutes"][below["cause"]] || 0} idle slot-minutes)" <>
        decision_text(decision) <> holder_text(holder)

    data = %{
      "seat" => below["seat"],
      "cause" => below["cause"],
      "minutes" => below["minutes"],
      "slots" => below["slots"],
      "decision" => decision,
      "holder" => holder
    }

    Lagrange.Loop.Inbox.alert(root, config, %{
      kind: "notice",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      data: data
    })

    Lagrange.Loop.Inbox.revise(root, key, reason, data)
    :open
  end

  defp decision_text(nil), do: "; no draft or ask holds ready changes back"

  defp decision_text(%{"action" => "approve", "change" => c, "starts" => n}),
    do: "; approve #{c} to start #{changes(n)}"

  defp decision_text(%{"action" => "answer", "change" => c, "starts" => n}),
    do: "; answer the ask of #{c} to start #{changes(n)}"

  @doc """
  The holder whose locks or claims the most `waiting` lines wait on
  (`coding-loop/FR-10155` lines, `coding-loop/FR-10156`): `%{"holder",
  "changes", "locks"}`, the holder named by its change when the line gives
  one, the first by name on a tie; nil when no line waits on a lock.
  """
  @spec holder([{String.t(), String.t()}]) :: map() | nil
  def holder(waiting) do
    waiting
    |> Enum.flat_map(fn {change, reason} ->
      with "claim" <- cause(reason),
           [_, lock, by | rest] <-
             Regex.run(~r/^waiting on (.+) held by (.+?)(?: for change (\S+))?(?:; .*)?$/, reason) do
        [{Enum.find(rest, by, &(&1 != "")), change, lock}]
      else
        _ -> []
      end
    end)
    |> Enum.group_by(&elem(&1, 0))
    |> Enum.map(fn {holder, rows} ->
      %{
        "holder" => holder,
        "changes" => rows |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length(),
        "locks" => rows |> Enum.map(&elem(&1, 2)) |> Enum.uniq() |> Enum.sort()
      }
    end)
    |> Enum.sort_by(&{-&1["changes"], &1["holder"]})
    |> List.first()
  end

  defp holder_text(nil), do: ""

  defp holder_text(%{"holder" => h, "changes" => n, "locks" => locks}),
    do: "; #{changes(n)} wait on locks held by #{h}: #{Enum.join(Enum.take(locks, 3), ", ")}"

  defp changes(1), do: "1 change"
  defp changes(n), do: "#{n} changes"

  @doc """
  The seat in `root` over the #{div(@busy_s, 60)} minutes up to `now`
  (`coding-loop/FR-2132`): its `"share"` (whole percent of the `lanes`
  slot-minutes spent coding, as `days/3` counts it, rounded down), `"under"`
  (the share is under #{@busy_share}%), `"no_work"` (an idle minute of the
  window counts under `no_work`), the `"idle_minutes"` by cause and the top
  `"cause"`; nil with no tick record in the window.
  """
  @spec busy(Path.t(), DateTime.t()) :: map() | nil
  def busy(root, now) do
    from = DateTime.add(now, -@busy_s)

    with [_ | _] = spans <- ticks(root, DateTime.add(from, -@span_s), now),
         {slots, coding, idle} when slots > 0 <- sums(spans, waits(root, from, now), from, now) do
      {_a, _b, last} = List.last(spans)
      share = 100 * coding / slots

      %{
        "seat" => last["seat"],
        "share" => trunc(share),
        "under" => share < @busy_share,
        "no_work" => (idle["no_work"] || 0) > 0,
        "idle_minutes" => for({c, m} <- idle, round(m) > 0, into: %{}, do: {c, round(m)}),
        "cause" => top(Map.delete(idle, "no_work"))
      }
    else
      _ -> nil
    end
  end

  @doc """
  The seat's inbox item of `coding-loop/FR-2132` (design D1-D3) at `now`:
  while `busy/2` gives a share under #{@busy_share}% with no `no_work` minute,
  one item keyed `seat-busy:<seat>` naming the share, the idle slot-minutes
  by cause and the top cause, rewritten each tick while it stays open; closed
  at the first tick whose share is at least #{@busy_share}%. A window with a
  `no_work` minute leaves an open item as it is. `:open`, `:closed` or
  `:none`.
  """
  @spec busy_item(Path.t(), DateTime.t(), keyword() | nil, [{String.t(), String.t()}]) ::
          :open | :closed | :none
  def busy_item(root, now, config, waiting \\ []) do
    case busy(root, now) do
      %{"under" => false, "seat" => seat} ->
        Lagrange.Loop.Inbox.close(root, "seat-busy:#{seat}")
        :closed

      %{"under" => true, "no_work" => false} = busy ->
        open_busy(root, config, busy, holder(waiting))

      _ ->
        :none
    end
  end

  defp open_busy(root, config, busy, holder) do
    key = "seat-busy:#{busy["seat"]}"

    idle =
      busy["idle_minutes"]
      |> Enum.sort_by(fn {c, m} -> {-m, rank(c)} end)
      |> Enum.map_join(", ", fn {c, m} -> "#{c} #{m}" end)

    reason =
      "Seat #{busy["seat"]} coded #{busy["share"]}% of its slot-minutes over the last " <>
        "#{div(@busy_s, 60)} minutes while work waited; idle slot-minutes: #{idle}; " <>
        "mostly #{busy["cause"]}" <> holder_text(holder)

    data = busy |> Map.take(~w(seat share idle_minutes cause)) |> Map.put("holder", holder)

    Lagrange.Loop.Inbox.alert(root, config, %{
      kind: "notice",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      data: data
    })

    Lagrange.Loop.Inbox.revise(root, key, reason, data)
    :open
  end

  @doc """
  The one decision that would start the most changes (design D5): approving
  a draft starts the changes behind it, answering the ask a change waits on
  starts it and those behind it, both by the count `coding-loop/FR-492`
  ranks by (`Lagrange.Loop.Watch.rank/1`). `%{"action", "change",
  "starts"}`, the first on a tie, nil when none starts anything.
  """
  @spec fill([map()], [{String.t(), String.t()}]) :: map() | nil
  def fill(rows, waiting) do
    ranked = Lagrange.Loop.Watch.rank(rows)
    behind = Map.new(ranked, &{&1.id, &1.waiting})

    drafts =
      for r <- ranked,
          r.status in [nil, "draft"],
          r.waiting > 0,
          do: %{"action" => "approve", "change" => r.id, "starts" => r.waiting}

    asks =
      for {change, reason} <- waiting,
          cause(reason) == "ask",
          do: %{"action" => "answer", "change" => change, "starts" => 1 + (behind[change] || 0)}

    Enum.max_by(drafts ++ asks, & &1["starts"], fn -> nil end)
  end

  defp below?(%{"target" => t, "running" => r}) when is_integer(t) and is_integer(r), do: r < t
  defp below?(_data), do: false

  # The cause with the most slot-minutes, the first of `causes/0` on a tie.
  defp top(idle) when map_size(idle) == 0, do: "no_work"

  defp top(idle),
    do: idle |> Enum.max_by(fn {c, m} -> {m, -(rank(c) || length(@causes))} end) |> elem(0)

  @doc """
  Writes the `seat_below_target` rows of the seat in `root` to the verdict
  stream at `stream` once it has run below its target for `refill_after`
  minutes (`loop:` setting, default #{@refill_after}) with the cause
  `no_work`, `ask` or `dependency` (`coding-loop/FR-563`, design D4): for
  `ask`, one row per open ask of the repository up to the empty slots, each
  naming its `run` and 1 slot; else one row naming the slots. A row's id
  holds the start of the stretch below target, so the steward acts on it
  once. A stream whose directory does not exist is a host without one, and
  nothing is written. Returns the rows written.
  """
  @spec refill(Path.t(), DateTime.t(), keyword(), Path.t() | nil) :: [map()]
  def refill(_root, _now, _config, nil), do: []

  def refill(root, now, config, stream) do
    with true <- File.dir?(Path.dirname(stream)),
         %{} = below <- below(root, now),
         true <- below["minutes"] >= (config[:refill_after] || @refill_after),
         true <- below["cause"] in @refills do
      repo = Lagrange.Loop.Steward.Repository.name(root)

      base = %{
        "row" => "seat_below_target",
        "repo" => repo,
        "root" => root,
        "seat" => below["seat"],
        "cause" => below["cause"],
        "minutes" => below["minutes"],
        "since" => below["since"],
        "at" => DateTime.to_iso8601(now)
      }

      key = "seat_below_target:#{below["seat"]}:#{below["since"]}"

      rows =
        if below["cause"] == "ask" do
          stream
          |> Lagrange.Loop.AskStream.open()
          |> Enum.filter(&((&1["root"] == root or &1["repo"] == repo) and is_binary(&1["run"])))
          |> Enum.take(max(below["slots"], 0))
          |> Enum.map(fn ask ->
            Map.merge(base, %{
              "id" => "#{key}:#{ask["run"]}",
              "run" => ask["run"],
              "change" => ask["change"],
              "task" => ask["task"],
              "slots" => 1
            })
          end)
        else
          [Map.merge(base, %{"id" => key, "slots" => below["slots"]})]
        end

      Enum.each(rows, &Lagrange.Loop.Verdicts.append(stream, &1))
      rows
    else
      _ -> []
    end
  end

  @doc """
  One tick's idle slots by cause (`coding-loop/FR-562`, design D3): of the
  `lanes` the `running` loops leave empty, a slot a `parked` loop holds is
  `ask`; each other takes the cause of one `waiting` reason (`cause/1`), the
  first of `causes/0` first, and a slot no reason fills is `no_work`. Each
  slot counts once.
  """
  @spec idle(map()) :: %{String.t() => pos_integer()}
  def idle(%{lanes: lanes, running: running, parked: parked, waiting: reasons}) do
    empty = max(lanes - running, 0)
    asks = min(parked, empty)
    rest = empty - asks

    filled =
      reasons
      |> Enum.map(&cause/1)
      |> Enum.sort_by(&rank/1)
      |> Enum.take(rest)

    [{"ask", asks}, {"no_work", rest - length(filled)} | Enum.map(filled, &{&1, 1})]
    |> Enum.reduce(%{}, fn {c, n}, acc -> Map.update(acc, c, n, &(&1 + n)) end)
    |> Map.reject(fn {_c, n} -> n == 0 end)
  end

  @doc """
  The idle cause of one wait line of the watch's decision. A lock or claim
  line and a dependency line are read by their shape first
  (`coding-loop/FR-10155`), so a holder's path or a change's name never
  reads as a gate, a landing or an ask.
  """
  @spec cause(String.t()) :: String.t()
  def cause(reason) do
    cond do
      reason =~ "narrowed from" ->
        "load"

      reason =~ ~r/^waiting on (the|an) .+ held by |claim/ ->
        "claim"

      reason =~ ~r/the seat's target|machine's limit|waiting: share|no free slot|host's order/ ->
        "limit"

      reason =~ ~r/^waiting on (?!the |an |a )/ ->
        "dependency"

      reason =~ ~r/answer|\bask|person|question/ ->
        "ask"

      reason =~ ~r/\bland|merge queue|train/ ->
        "land_wait"

      reason =~ ~r/\bgate\b|\bcheck/ ->
        "gate_wait"

      reason =~ ~r/^waiting on / and not (reason =~ " held by ") ->
        "dependency"

      true ->
        "hold"
    end
  end

  defp rank(cause), do: Enum.find_index(@causes, &(&1 == cause))

  @doc """
  The seat figures of `coding-loop/FR-562` in `root` per UTC day of `dates`
  up to `now`, and a total: `"coding_share"` (percent of the `lanes`
  slot-minutes in which a loop held a slot and neither waited on a turn nor
  ran a gate, `nil` with no tick) and `"idle_minutes"` by cause. A tick record
  stands until the next, at most #{@span_s} s; a loop's `gate_run` counts its
  duration as `gate_wait`, and its `turn_waiting` (`load`, or `limit` with a
  usage limit) and `limit_hold` (`limit`) until its next `turn`.
  """
  @spec days(Path.t(), [Date.t()], DateTime.t()) :: [map()]
  def days(root, dates, now) do
    from = DateTime.new!(List.first(dates), ~T[00:00:00])
    to = Enum.min([DateTime.new!(Date.add(List.last(dates), 1), ~T[00:00:00]), now], DateTime)
    spans = ticks(root, from, to)
    waits = waits(root, from, to)

    rows =
      for d <- dates do
        lo = Enum.max([DateTime.new!(d, ~T[00:00:00]), from], DateTime)
        hi = Enum.min([DateTime.new!(Date.add(d, 1), ~T[00:00:00]), to], DateTime)
        figures(spans, waits, lo, hi)
      end

    rows ++ [figures(spans, waits, from, to)]
  end

  @doc "One line of the seat's last tick for `status`, `\"\"` for none."
  @spec line(Path.t()) :: String.t()
  def line(root) do
    case last(root) do
      %{"target" => t, "lanes" => lanes, "running" => running} = d when is_integer(t) ->
        narrowed = if t < lanes, do: ", narrowed from #{lanes} under load", else: ""
        idle = Enum.map_join(d["idle"] || %{}, "", fn {c, n} -> ", #{c} #{n}" end)
        "Seat #{d["seat"]}: target #{t} loops#{narrowed}, running #{running}#{idle}\n\n"

      _ ->
        ""
    end
  end

  # Each tick record as `{from, to, data}`, cut at the next record or the span cap.
  defp ticks(root, from, to) do
    Event
    |> Ash.Query.filter(
      repo_root == ^root and kind == @kind and
        fragment("(?->>'at')::timestamptz >= ?", data, ^from) and
        fragment("(?->>'at')::timestamptz < ?", data, ^to)
    )
    |> Ash.Query.select([:data])
    |> Ash.read!()
    |> Enum.map(&{since(&1.data["at"]), &1.data})
    |> Enum.reject(&is_nil(elem(&1, 0)))
    |> Enum.sort_by(&elem(&1, 0), DateTime)
    |> then(fn records ->
      ends = Enum.map(Enum.drop(records, 1), &elem(&1, 0)) ++ [to]

      Enum.zip_with(records, ends, fn {at, d}, next ->
        {at, Enum.min([next, DateTime.add(at, @span_s), to], DateTime), d}
      end)
    end)
  end

  # The intervals a live loop held its slot without coding, as `{from, to, cause}`.
  defp waits(root, from, to) do
    events =
      Event
      |> Ash.Query.filter(
        repo_root == ^root and not is_nil(loop_id) and
          kind in ["gate_run", "turn_waiting", "limit_hold", "turn"] and
          inserted_at >= ^DateTime.add(from, -86_400) and inserted_at < ^to
      )
      |> Ash.Query.sort(seq: :asc)
      |> Ash.read!()

    gates =
      for %{kind: "gate_run", data: %{"duration_ms" => ms}} = e <- events, is_integer(ms) do
        {DateTime.add(e.inserted_at, -ms, :millisecond), e.inserted_at, "gate_wait"}
      end

    held =
      events
      |> Enum.group_by(& &1.loop_id)
      |> Enum.flat_map(fn {_loop, list} -> held(list, to) end)

    gates ++ held
  end

  defp held(events, to) do
    events
    |> Enum.chunk_while(
      nil,
      fn
        %{kind: "turn"} = e, {at, cause} -> {:cont, {at, turn_start(e), cause}, nil}
        %{kind: "turn"}, nil -> {:cont, nil}
        %{kind: "gate_run"}, acc -> {:cont, acc}
        e, nil -> {:cont, {e.inserted_at, held_cause(e)}}
        _e, acc -> {:cont, acc}
      end,
      fn
        nil -> {:cont, nil}
        {at, cause} -> {:cont, {at, to, cause}, nil}
      end
    )
  end

  defp turn_start(%{data: %{"wall_ms" => ms}} = e) when is_integer(ms),
    do: DateTime.add(e.inserted_at, -ms, :millisecond)

  defp turn_start(e), do: e.inserted_at

  defp held_cause(%{kind: "turn_waiting", data: %{"limit_until" => _}}), do: "limit"
  defp held_cause(%{kind: "turn_waiting"}), do: "load"
  defp held_cause(%{kind: "limit_hold"}), do: "limit"

  defp figures([], _waits, _lo, _hi), do: %{"coding_share" => nil, "idle_minutes" => %{}}

  defp figures(spans, waits, lo, hi) do
    {slots, coding, idle} = sums(spans, waits, lo, hi)

    %{
      "coding_share" => if(slots > 0, do: round(100 * coding / slots)),
      "idle_minutes" => for({c, m} <- idle, round(m) > 0, into: %{}, do: {c, round(m)})
    }
  end

  # The `lanes` slot-minutes, the coding slot-minutes and the idle
  # slot-minutes by cause of `spans` and `waits` inside [lo, hi).
  defp sums(spans, waits, lo, hi) do
    {slots, holding, idle} =
      Enum.reduce(spans, {0.0, 0.0, %{}}, fn {a, b, d}, {slots, holding, idle} ->
        m = overlap(a, b, lo, hi)

        idle =
          Enum.reduce(d["idle"] || %{}, idle, fn {c, n}, acc ->
            Map.update(acc, c, n * m, &(&1 + n * m))
          end)

        {slots + (d["lanes"] || 0) * m, holding + (d["running"] || 0) * m, idle}
      end)

    waited =
      Enum.reduce(waits, %{}, fn {a, b, c}, acc ->
        Map.update(acc, c, overlap(a, b, lo, hi), &(&1 + overlap(a, b, lo, hi)))
      end)

    coding = max(holding - Enum.sum(Map.values(waited)), 0.0)
    {slots, coding, Map.merge(idle, waited, fn _c, x, y -> x + y end)}
  end

  # The minutes of [a, b) inside [lo, hi).
  defp overlap(a, b, lo, hi) do
    s = Enum.max([a, lo], DateTime)
    e = Enum.min([b, hi], DateTime)
    max(DateTime.diff(e, s, :second), 0) / 60
  end

  defp since(nil), do: nil

  defp since(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp hostname do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end
end
