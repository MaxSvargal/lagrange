defmodule Lagrange.Loop.Failures do
  @moduledoc """
  The retry or the question of a failed change (`coding-loop/FR-665`,
  `coding-loop/FR-570`, `coding-loop/FR-571`). For each approved or
  in-progress change (`coding-loop/FR-2143`) whose newest code loop, refused, orphaned and slot-timed-out loops aside,
  ended `failed` outside a platform crash (`coding-loop/FR-325` restarts
  those), `held/4` reads a head: the failed loop, its class from its events
  (`transient`, `merits` or `unrecorded`), the failed loops of that class in a row, and
  the case, `:due` (the tick may start it again), `:waiting` or `:final`,
  with the wait line and the dependants' blocker text.

  A `transient` failure is due after a backoff of 10 minutes doubled per
  retry up to 60, one that ended placing its worktree at once
  (`coding-loop/FR-1599`), as one withdrawn for a new reading of its hold
  (`coding-loop/FR-12413`); a `merits` one once the base moved past the loop's commit
  or `failed_retry_hours:` passed since its last event. Either retries at
  most `failed_retries:` times in a row; past them it is due again once the
  base moved past the newest loop's commit. An `unrecorded` one, whose loop
  names no cause, is retried once as a `transient` one. A due head only lets
  the change start: `Lagrange.Loop.Watch.decide/2` starts at most the free
  turns of its limit in one tick. `alert/4` keeps one orchestrator
  item per change and class (`failed:<change>:<class>`) for a waiting
  `merits` head and a final one of another class, and the person item of a final
  `merits` head, and writes the parked item into the wait lines.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Blocked, Crashes, Git, HostCheck, Inbox, Reap, Settle}
  alias Lagrange.Loop.Store.{Event, Loop}

  @oom "Failed with result 'oom-kill'"
  @transient_outcomes ["harness", "capped"]
  @ended [:failed, :stalled]

  @typedoc "One failed change's head."
  @type head :: %{
          change: String.t(),
          loop: struct(),
          at: DateTime.t(),
          class: String.t(),
          error: String.t(),
          at_once: boolean(),
          count: pos_integer(),
          of: non_neg_integer(),
          hours: non_neg_integer(),
          case: :due | :waiting | :final | :answering,
          line: String.t(),
          blocker: String.t()
        }

  @doc """
  The heads of the `approved` changes of `root` whose newest code loop
  failed, read against the base commit `commit` of ref `base`, at
  `tick.now` under the `tick.health` settings (`failed_retries:`,
  `failed_retry_hours:`).
  """
  @spec held(Path.t(), {String.t(), String.t() | nil}, [String.t()], %{
          now: DateTime.t(),
          health: keyword()
        }) :: %{String.t() => head()}
  def held(root, {base, commit}, approved, %{now: now, health: health} = at) do
    {loops, aside} = read(root)

    platform = platform(root)
    failed? = &(&1.outcome == :failed and not MapSet.member?(platform, &1.id))

    newest =
      for change <- approved,
          [loop | _] = ls <- [Enum.filter(loops, &(change in &1.changes and &1.id not in aside))],
          failed?.(loop),
          into: %{},
          do: {change, Enum.take_while(ls, failed?)}

    events = loop_events(root, for({_, ls} <- newest, l <- ls, do: l.id))
    limit = at[:load_per_core]
    tick = %{base: base, now: now, passes: at[:passes] || [], limit: limit}
    class_of = &if(HostCheck.class(&1, limit), do: "transient", else: class(&1))
    retries = health[:failed_retries] || 2

    answering = Reap.answering(for {_, [loop | _]} <- newest, do: loop.id)

    Map.new(newest, fn {change, [loop | _] = row} ->
      mine = Map.get(events, loop.id, [])
      class = class_of.(mine)

      head = %{
        change: change,
        loop: loop,
        at: last_at(mine) || loop.inserted_at,
        class: class,
        error: error(mine),
        at_once: withdrawn?(mine) or Enum.any?(mine, &(&1.kind == "worktree_failed")),
        host: HostCheck.class(mine, limit),
        count:
          row
          |> Enum.take_while(&(class_of.(Map.get(events, &1.id, [])) == class))
          |> length(),
        of: if(class == "unrecorded", do: min(retries, 1), else: retries),
        hours: health[:failed_retry_hours] || 6
      }

      head =
        if loop.id in answering,
          do:
            lines(
              Map.merge(head, %{case: :answering, text: "a delivered answer runs it again now"})
            ),
          else: decide(head, tick, moved?(root, loop.commit, commit))

      {change, head}
    end)
  end

  # The code loops of `root` newest first, refused ones aside, and the ids of
  # those orphaned or timed out in a slot wait, which `Lagrange.Loop.Watch`
  # starts again on their own path.
  defp read(root) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        (kind == "code" or is_nil(kind)) and (is_nil(outcome) or outcome != :refused)
      )
      |> Ash.read!()

    aside =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["orphaned", "slot_timeout"])
      |> Ash.read!()
      |> MapSet.new(& &1.loop_id)

    {loops, aside}
  end

  defp loop_events(_root, []), do: %{}

  defp loop_events(root, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(loop_id in ^ids)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id)
  end

  defp last_at([]), do: nil
  defp last_at(events), do: events |> Enum.map(& &1.inserted_at) |> Enum.max(DateTime)

  @doc """
  The class of a failed loop from its `events` (`coding-loop/FR-570`):
  `transient` on an OOM kill or a signal, a harness fault or turn timeout,
  a platform crash, a slot that failed to prepare, a gate or a worktree
  placement that ended on the environment, on load or with exit 75, or a
  host cause, and when no work of its own failed and the platform ended it:
  a hold, a dependency, a moved base, a newer loop or a run past its wait
  (`coding-loop/FR-12496`); `merits` on a crash, a stalled or refused verdict or a
  run withdrawn for any other reason; `unrecorded` when no event names a cause.
  """
  @spec class([struct()]) :: String.t()
  def class(events) do
    cond do
      Enum.any?(events, &transient?/1) or withdrawn?(events) -> "transient"
      Enum.any?(events, &failure?/1) -> "merits"
      true -> "unrecorded"
    end
  end

  defp withdrawn?(events),
    do: Enum.any?(events, &platform_end?/1) and not Enum.any?(events, &failure?/1)

  # The reasons of the platform's own withdrawals, beside those `Lagrange.Loop.Inbox`
  # marks `own` and those `Blocked`, `Inbox` and `Settle` know: an event stored
  # before the mark holds its reason alone.
  @ends [
    ~r/\Athe hold .+ lifted\z/,
    ~r/\Aretried (on a moved base|after its backoff)\z/,
    ~r/\Ait waited with no /,
    ~r/\Aits loop (was superseded by loop |ended; re-run on current main)/,
    ~r/\A(held by its (dependency|marker)|skipped by its marker|behind the hold of |held behind )/,
    ~r/\A(waits on after:|answered through |moved to |its change no longer exists)/,
    ~r/\Athe base or the change moved past its person-owned red/,
    ~r/\Ablocked: .+; the picker takes the task again\z/s,
    ~r/\Aits change \S+ is archived on /,
    ~r/\Atask \S+ is in neither tasks\.md of /,
    ~r/\A(settled: )?.+ is no longer (an open change|a task of \S+) on the base/,
    ~r/\Asettled: .+ (is ticked on the base|is already committed at) /,
    ~r/\Asettled: what \S+ repairs no longer stands at /,
    ~r/\Aits run was left running by delivery /
  ]

  defp platform_end?(%{kind: "skipped", data: %{"withdrawn" => _, "own" => true}}), do: true

  defp platform_end?(%{kind: "skipped", data: %{"withdrawn" => _, "reason" => reason}}),
    do:
      Blocked.reread?(reason) or Inbox.done?(reason) or Settle.retried?(reason) or
        Enum.any?(@ends, &(reason =~ &1))

  defp platform_end?(%{kind: "delivery_failed", data: %{"reason" => reason}}),
    do: Enum.any?(@ends, &(reason =~ &1))

  defp platform_end?(%{kind: "reaped", data: %{"to" => "failed"}}), do: true
  defp platform_end?(%{kind: "duplicate"}), do: true
  defp platform_end?(_event), do: false

  defp failure?(%{kind: "crashed"}), do: true
  defp failure?(%{kind: "verdict", data: %{"verdict" => v}}), do: v in ["stalled", "refused"]

  # An end `failed` names no cause: the crash, the verdict or the withdrawal beside it does.
  defp failure?(%{kind: "loop_ended", data: %{"outcome" => o}}), do: o in ["stalled", "refused"]

  defp failure?(%{kind: "skipped", data: %{"withdrawn" => _}} = e), do: not platform_end?(e)
  defp failure?(_event), do: false

  defp transient?(%{kind: "harness_fault"}), do: true
  defp transient?(%{kind: "crashed"} = event), do: Crashes.platform?(event)
  defp transient?(%{kind: "prepared", data: %{"status" => "failed"}}), do: true

  defp transient?(%{data: data}) when is_map(data) do
    data["result"] in ["oom-kill", "signal"] or
      String.contains?(to_string(data["tail"]), @oom) or
      data["environment"] not in [nil, ""] or
      to_string(data["outcome"]) in @transient_outcomes or
      data["exit"] == 75 or
      data["cause"] == "host"
  end

  defp transient?(_event), do: false

  # The first line of the newest error a failed loop recorded.
  defp error(events) do
    events
    |> Enum.sort_by(& &1.inserted_at, {:desc, DateTime})
    |> Enum.find_value("no error recorded", fn e ->
      text = e.data["error"] || e.data["reason"]
      if text not in [nil, ""], do: text |> to_string() |> first_line()
    end)
  end

  defp first_line(text), do: text |> String.split("\n", trim: true) |> List.first("")

  @doc """
  The case of `head` for the tick `tick` (`:base`, `:now`), given whether
  its base `moved?`, with the wait line and the blocker text
  (`coding-loop/FR-665`, `coding-loop/FR-570`, `coding-loop/FR-571`).
  """
  @spec decide(map(), map(), boolean()) :: head()
  def decide(%{count: count, of: retries} = head, tick, moved?)
      when is_integer(count) and is_integer(retries) do
    head = Map.put_new(head, :class, "merits")
    of = "(retry #{count} of #{retries})"

    {kind, text} =
      cond do
        count > retries and moved? ->
          {:due, "retries now: #{tick.base} moved past its last try #{of}"}

        count > retries and head.class != "merits" ->
          {:final,
           "#{count} retries used of #{retries}; retries again when #{moves(tick.base, head.loop.commit)}"}

        count > retries ->
          {:final,
           "failed #{count} times in a row, #{retries} of #{retries} retries used; " <>
             "retries when #{moves(tick.base, head.loop.commit)} or when mix lagrange.loop resume --change #{head.change} hands it back"}

        head.class != "merits" and head[:host] != nil and tick[:passes] not in [nil, []] ->
          case HostCheck.green(tick.passes, head.at, tick[:limit], tick.now) do
            nil ->
              {:waiting,
               "retries at the first steward pass that reads the host green (#{head.host}) #{of}"}

            pass ->
              {:due,
               "retries now: the steward read the host green at #{iso(pass.inserted_at)} #{of}"}
          end

        head.class != "merits" ->
          until = DateTime.add(head.at, backoff(head, count))

          if DateTime.compare(tick.now, until) != :lt,
            do: {:due, "retries now #{of}"},
            else: {:waiting, "retries at #{iso(until)} #{of}"}

        moved? or DateTime.compare(tick.now, DateTime.add(head.at, head.hours * 3600)) != :lt ->
          {:due, "retries now #{of}"}

        true ->
          until = DateTime.add(head.at, head.hours * 3600)

          {:waiting,
           "retries when #{moves(tick.base, head.loop.commit)} or at #{iso(until)} #{of}"}
      end

    lines(Map.merge(head, %{case: kind, text: text}))
  end

  defp backoff(%{at_once: true}, _count), do: 0
  defp backoff(_head, count), do: Crashes.backoff(count)

  defp lines(head) do
    run = String.slice(head.loop.id, 0, 8)
    parked = if head[:item], do: "parked, item #{head.item}; ", else: ""

    ended =
      "loop #{run} ended failed at #{iso(head.at)}; failed (#{head.class}); #{parked}#{head.text}"

    Map.merge(head, %{line: "its " <> ended, blocker: "whose " <> ended})
  end

  defp moves(base, nil), do: "#{base} moves on"
  defp moves(base, commit), do: "#{base} moves past #{String.slice(commit, 0, 8)}"

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp moved?(_root, nil, _commit), do: false
  defp moved?(_root, _from, nil), do: false

  defp moved?(root, from, commit),
    do: from != commit and Git.ancestor?(root, from, commit)

  @doc """
  Keeps the items of `heads` and closes the other `failed:` items: one
  orchestrator item `failed:<change>:<class>` for a waiting `merits` head
  and a final one of another class, naming the class, the error's first line,
  the changes `dependants` lists for it and a recommended answer
  (`coding-loop/FR-570`), and one person item for a final `merits` head
  (`coding-loop/FR-665`). The heads, each parked one's lines naming its
  item (`coding-loop/FR-571`).
  """
  @spec alert(Path.t(), keyword() | nil, %{String.t() => head()}, %{
          String.t() => [String.t()]
        }) :: %{String.t() => head()}
  def alert(root, config, heads, dependants \\ %{}) do
    {heads, keys} =
      Enum.map_reduce(heads, [], fn {change, head}, keys ->
        case item(change, head, Map.get(dependants, change, [])) do
          nil ->
            {{change, head}, keys}

          attrs ->
            Inbox.alert(root, config, attrs)
            item = Inbox.open(root, attrs)
            {{change, lines(Map.put(head, :item, item.id))}, [attrs.key | keys]}
        end
      end)

    Inbox.close(root, "failed:", keys)
    Map.new(heads)
  end

  defp item(change, %{case: :final, class: "transient"} = head, dependants) do
    run = String.slice(head.loop.id, 0, 8)

    orchestrator(
      change,
      head,
      dependants,
      "its loops failed (transient) #{head.count} times in a row, #{head.of} of #{head.of} retries used; " <>
        "recommended: mix lagrange.loop run #{change} --from #{run}"
    )
  end

  # `coding-loop/FR-12496`: twice no cause is a fault of the platform's record, not of the change.
  defp item(change, %{case: :final, class: "unrecorded"} = head, dependants) do
    run = String.slice(head.loop.id, 0, 8)

    orchestrator(
      change,
      head,
      dependants,
      "a platform fault: its loops ended failed #{head.count} times in a row with no cause recorded; " <>
        "loop #{run} holds no crash, verdict, withdrawal or host event; " <>
        "recommended: repair the path that ended it unrecorded, #{change} itself needs no edit"
    )
  end

  defp item(change, %{case: :final} = head, _dependants) do
    run = String.slice(head.loop.id, 0, 8)

    %{
      kind: "failed",
      addressee: "person",
      change: change,
      key: "failed:#{change}:#{head.loop.id}",
      reason:
        "its loops failed #{head.count} times in a row, #{head.of} of #{head.of} retries used; " <>
          "the watch starts it again once its base moves past its commit; " <>
          "run it by hand now with mix lagrange.loop run #{change} --from #{run}",
      evidence: "mix lagrange.loop log #{run}"
    }
  end

  defp item(change, %{case: c, class: "merits"} = head, dependants) when c in [:waiting, :due] do
    orchestrator(
      change,
      head,
      dependants,
      "its loop failed (merits); recommended: an SCR or a task edit for #{change}, " <>
        "then mix lagrange.loop resume --change #{change}"
    )
  end

  defp item(_change, _head, _dependants), do: nil

  @doc """
  The newest failed code loops of `root` whose change is still open in
  `openspec/changes/` with neither a pending retry nor an open `failed`
  item (`coding-loop/FR-571`): `{change, loop}`, oldest first. A
  `transient` loop always has a pending retry or an item, so only `merits`
  and `unrecorded` ones count.
  """
  @spec untriaged(Path.t()) :: [{String.t(), struct()}]
  def untriaged(root) do
    {loops, aside} = read(root)
    platform = platform(root)
    items = for i <- Inbox.items(root), i.kind == "failed", into: MapSet.new(), do: i.change
    dir = Path.join(root, "openspec/changes")

    newest =
      loops
      |> Enum.reject(&(&1.id in aside))
      |> Enum.flat_map(fn l -> for c <- l.changes, do: {c, l} end)
      |> Enum.uniq_by(&elem(&1, 0))
      |> Enum.filter(fn {c, l} ->
        l.outcome == :failed and not MapSet.member?(platform, l.id) and
          not MapSet.member?(items, c) and File.dir?(Path.join(dir, c))
      end)

    answering = Reap.answering(for({_, l} <- newest, do: l.id))
    newest = Enum.reject(newest, fn {_, l} -> l.id in answering end)
    events = loop_events(root, for({_, l} <- newest, do: l.id))

    newest
    |> Enum.filter(fn {_, l} -> class(Map.get(events, l.id, [])) != "transient" end)
    |> Enum.reverse()
  end

  @doc """
  The figures of `mix lagrange.loop metrics` for each of `dates` and their
  total (`coding-loop/FR-571`): `failed_merits`, the failed code loops of the
  day by their own work, and `failed_transient`, the others; `retries_converged`, the loops of
  the day that converged right after a failed loop of their change; and
  `untriaged`, the loops of `untriaged/1` that ended that day.
  """
  @spec days(Path.t(), [Date.t()]) :: [map()]
  def days(root, dates) do
    {loops, aside} = read(root)
    platform = platform(root)
    loops = Enum.reject(loops, &(&1.id in aside or MapSet.member?(platform, &1.id)))
    failed = Enum.filter(loops, &(&1.outcome == :failed))
    events = loop_events(root, Enum.map(failed, & &1.id))
    on = &DateTime.to_date(&1.finished_at || &1.inserted_at)

    classes = for l <- failed, do: {on.(l), class(Map.get(events, l.id, []))}

    retries =
      for c <- loops |> Enum.flat_map(& &1.changes) |> Enum.uniq(),
          [l, prev | _] <- loops |> Enum.filter(&(c in &1.changes)) |> Enum.chunk_every(2, 1),
          l.outcome == :converged and prev.outcome == :failed,
          uniq: true,
          do: {on.(l), l.id}

    open = for {_, l} <- untriaged(root), do: on.(l)

    row = fn pick ->
      %{
        "failed_transient" =>
          Enum.count(classes, &(pick.(elem(&1, 0)) and elem(&1, 1) != "merits")),
        "failed_merits" => Enum.count(classes, &(pick.(elem(&1, 0)) and elem(&1, 1) == "merits")),
        "retries_converged" => Enum.count(retries, &pick.(elem(&1, 0))),
        "untriaged" => Enum.count(open, pick)
      }
    end

    Enum.map(dates, fn d -> row.(&(&1 == d)) end) ++ [row.(&(&1 in dates))]
  end

  @doc """
  The changes of `changes` at the daily ceiling of `coding-loop/FR-570` at
  `tick.now`: the newest code loop ended `failed` or `stalled`, and
  `failed_retries:` plus one loops of it that each followed such a loop started in
  the 24 hours before. A start after a harness end (an orphaned or reaped
  loop marked `harness`, a `harness_fault`, a `unit_stopped`, a gate of
  class `harness` or exit 75) does not count: the ceiling holds a change
  for faults its agents caused. `change => %{count, of, loop, until, line,
  blocker}`, where `until` is when the oldest of those starts leaves the
  window.
  """
  @spec ceiling(Path.t(), [String.t()], %{now: DateTime.t(), health: keyword()}) :: %{
          String.t() => map()
        }
  def ceiling(root, changes, %{now: now, health: health}) do
    {loops, _aside} = read(root)
    of = (health[:failed_retries] || 2) + 1
    since = DateTime.add(now, -86_400)

    pairs =
      for change <- changes,
          [newest | _] = ls <- [Enum.filter(loops, &(change in &1.changes))],
          newest.outcome in @ended,
          pairs =
            for(
              [l, prev] <- Enum.chunk_every(ls, 2, 1, :discard),
              prev.outcome in @ended,
              do: {l, prev}
            ),
          pairs = Enum.filter(pairs, &(DateTime.compare(elem(&1, 0).inserted_at, since) == :gt)),
          length(pairs) >= of,
          into: %{},
          do: {change, {newest, pairs}}

    events = loop_events(root, for({_, {_, ps}} <- pairs, {_, prev} <- ps, do: prev.id))

    for {change, {newest, pairs}} <- pairs,
        starts = for({l, prev} <- pairs, not harness?(Map.get(events, prev.id, [])), do: l),
        length(starts) >= of,
        into: %{} do
      until = starts |> List.last() |> Map.fetch!(:inserted_at) |> DateTime.add(86_400)
      run = String.slice(newest.id, 0, 8)

      text =
        "loop #{run} ended #{newest.outcome}; it started #{length(starts)} times in 24 hours after a failure, " <>
          "at the ceiling of #{of}; starts again at #{iso(until)}"

      {change,
       %{
         count: length(starts),
         of: of,
         loop: newest,
         until: until,
         line: "its " <> text,
         blocker: "whose " <> text
       }}
    end
  end

  defp harness?(events), do: Enum.any?(events, &harness_end?/1)

  defp harness_end?(%{kind: kind}) when kind in ["harness_fault", "unit_stopped"], do: true

  defp harness_end?(%{kind: kind, data: %{"harness" => true}})
       when kind in ["orphaned", "reaped"],
       do: true

  defp harness_end?(%{data: data}) when is_map(data),
    do: data["class"] == "harness" or data["outcome"] == "harness" or data["exit"] == 75

  defp harness_end?(_event), do: false

  @doc """
  Keeps one orchestrator item `ceiling:<change>` for each change of
  `parked` (`ceiling/3`'s heads the tick holds), naming the count, the
  class and the first line of the last error, and closes the other
  `ceiling:` items (`coding-loop/FR-570`).
  """
  @spec park(Path.t(), keyword() | nil, %{String.t() => map()}) :: :ok
  def park(root, config, parked) do
    events = loop_events(root, for({_, h} <- parked, do: h.loop.id))

    keys =
      for {change, head} <- parked do
        mine = Map.get(events, head.loop.id, [])
        run = String.slice(head.loop.id, 0, 8)
        key = "ceiling:#{change}"

        Inbox.alert(root, config, %{
          kind: "failed",
          addressee: "orchestrator",
          change: change,
          key: key,
          reason:
            "#{change}: started #{head.count} times in 24 hours after a failure, at the ceiling of " <>
              "#{head.of}; failed (#{class(mine)}); the watch starts it again at #{iso(head.until)}. " <>
              "The last error: #{error(mine)}",
          evidence: "mix lagrange.loop log #{run}",
          data: %{"class" => class(mine), "count" => head.count}
        })

        key
      end

    Inbox.close(root, "ceiling:", keys)
  end

  defp platform(root),
    do: for({id, e} <- Crashes.events(root), Crashes.platform?(e), into: MapSet.new(), do: id)

  defp orchestrator(change, head, dependants, text) do
    run = String.slice(head.loop.id, 0, 8)

    waiting =
      if dependants == [],
        do: "no change waits on it",
        else: Enum.join(Enum.sort(dependants), ", ") <> " wait on it"

    %{
      kind: "failed",
      addressee: "orchestrator",
      change: change,
      key: "failed:#{change}:#{head.class}",
      reason: "#{change}: #{text}. The last error: #{head.error}. #{waiting}",
      evidence: "mix lagrange.loop log #{run}",
      data: %{"class" => head.class, "count" => head.count, "dependants" => dependants}
    }
  end
end
