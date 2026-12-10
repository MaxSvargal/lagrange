defmodule Lagrange.Loop.Forecast do
  @moduledoc """
  The forecast of `coding-loop/FR-934` and `FR-935`: list scheduling of a
  repository's changes over days from each stream's delivery rate. `run/2`
  is a pure function of the changes in the watch's start order and the
  rates, slots and holds.

  A change row holds `id`, `status`, `stream`, `milestone`, `open` and
  `total` tasks, `deps` (the open changes it waits on) and `unknown` (the
  dependencies naming no change). The inputs hold `rates` (per stream
  `median`, `p20`, `thin` and `concurrency`, weekly), `repo` (`median`,
  `p20`), `wip` (configured slots per stream), `limit` (the turn limit),
  `holds` (hold targets) and `all_since` (when an `all` hold began).
  """
  @moduledoc tier: :internal

  @week 7

  @type row :: %{
          required(:id) => String.t(),
          required(:status) => String.t() | nil,
          optional(atom()) => term()
        }

  @doc "The forecast of `rows`, in start order, under `inputs`."
  @spec run([row()], map()) :: map()
  def run(rows, inputs) do
    inputs =
      Map.merge(%{rates: %{}, repo: %{}, wip: %{}, limit: nil, holds: [], all_since: nil}, inputs)

    rows = Enum.map(rows, &normalize/1)
    rank = rows |> Enum.with_index(1) |> Map.new(fn {row, at} -> {row.id, at} end)
    unplaced = unplaced(rows, inputs)
    placeable = Enum.reject(rows, &Map.has_key?(unplaced, &1.id))
    rungs = rungs(placeable)
    slots = slots(placeable, inputs)
    expected = place(placeable, slots, inputs, :median)
    late = place(placeable, slots, inputs, :p20)
    chain = chain(placeable, expected)

    changes =
      Map.new(rows, fn row ->
        {row.id,
         %{
           start: at(expected[row.id], 1),
           end: at(expected[row.id], 2),
           late_end: at(late[row.id], 2),
           rung: rungs[row.id],
           rank: rank[row.id],
           critical: row.id in chain,
           held: held(row, inputs),
           reason: unplaced[row.id]
         }}
      end)

    %{
      changes: changes,
      streams: streams(placeable, slots, changes, inputs),
      repo: ends(Map.values(changes)),
      milestones: milestones(rows, changes),
      critical: chain,
      held: inputs.all_since,
      unplaced: unplaced |> Map.values() |> Enum.frequencies_by(&hd(String.split(&1, " ")))
    }
  end

  defp normalize(row) do
    %{stream: nil, milestone: nil, open: 0, total: 0, deps: [], unknown: []}
    |> Map.merge(row)
    |> Map.update!(:stream, &(&1 || "none"))
  end

  defp at(nil, _n), do: nil
  defp at(tuple, n), do: finite(elem(tuple, n))

  defp finite(:infinity), do: nil
  defp finite(value), do: value

  defp unplaced(rows, inputs) do
    ids = MapSet.new(rows, & &1.id)
    cycles = cycle_members(rows)

    base =
      for row <- rows, reason = reason(row, ids, cycles, inputs), into: %{}, do: {row.id, reason}

    propagate(rows, base)
  end

  defp reason(row, ids, cycles, inputs) do
    unknown = row.unknown ++ Enum.reject(row.deps, &MapSet.member?(ids, &1))

    cond do
      row.status in [nil, "draft"] -> "draft"
      MapSet.member?(cycles, row.id) -> "cycle"
      unknown != [] -> "unknown_dependency " <> Enum.join(unknown, ", ")
      row.total == 0 -> "no_tasks"
      rate(row, inputs, :median) in [nil, 0, 0.0] -> "no_rate"
      true -> nil
    end
  end

  defp propagate(rows, unplaced) do
    more =
      for row <- rows,
          not Map.has_key?(unplaced, row.id),
          Enum.any?(row.deps, &Map.has_key?(unplaced, &1)),
          do: {row.id, "after_unplaced"}

    if more == [], do: unplaced, else: propagate(rows, Map.merge(unplaced, Map.new(more)))
  end

  defp cycle_members(rows) do
    deps = Map.new(rows, &{&1.id, &1.deps})

    for id <- Map.keys(deps), reaches?(id, id, deps, MapSet.new()), into: MapSet.new(), do: id
  end

  defp reaches?(from, target, deps, seen) do
    Enum.any?(Map.get(deps, from, []), fn dep ->
      dep == target or
        (not MapSet.member?(seen, dep) and reaches?(dep, target, deps, MapSet.put(seen, dep)))
    end)
  end

  defp rate(row, inputs, kind), do: stream_rate(row, inputs, kind) || inputs.repo[kind]

  defp stream_rate(row, inputs, kind) do
    with %{thin: false} = stream <- inputs.rates[row.stream],
         value when is_number(value) and value > 0 <- stream[kind] do
      value
    else
      _ -> nil
    end
  end

  defp thin?(row, inputs, kind), do: stream_rate(row, inputs, kind) == nil

  defp rungs(rows) do
    deps = Map.new(rows, &{&1.id, &1.deps})
    Enum.reduce(rows, %{}, fn row, acc -> elem(rung(row.id, deps, acc), 1) end)
  end

  defp rung(id, deps, acc) do
    case acc do
      %{^id => value} ->
        {value, acc}

      _ ->
        {values, acc} = Enum.map_reduce(deps[id], acc, &rung(&1, deps, &2))
        value = if values == [], do: 0, else: Enum.max(values) + 1
        {value, Map.put(acc, id, value)}
    end
  end

  defp slots(rows, inputs) do
    wanted =
      for stream <- rows |> Enum.map(& &1.stream) |> Enum.uniq(), into: %{} do
        configured = inputs.wip[stream]
        measured = inputs.rates[stream][:concurrency]
        n = configured || (measured && round(measured)) || 1
        {stream, max(n, 1)}
      end

    cap(wanted, inputs.limit)
  end

  defp cap(slots, nil), do: slots

  defp cap(slots, limit) do
    if Enum.sum(Map.values(slots)) > limit and Enum.any?(slots, fn {_, n} -> n > 1 end) do
      {stream, n} = Enum.max_by(slots, &elem(&1, 1))
      cap(Map.put(slots, stream, n - 1), limit)
    else
      slots
    end
  end

  defp speed(row, slots, inputs, kind) do
    rate = if thin?(row, inputs, kind), do: inputs.repo[kind], else: rate(row, inputs, kind)
    per = if thin?(row, inputs, kind), do: Enum.sum(Map.values(slots)), else: slots[row.stream]
    (rate || 0) / @week / per
  end

  defp place(rows, slots, inputs, kind) do
    ordered = Enum.sort_by(rows, &(&1.status != "in-progress"))
    loop(ordered, %{}, 0, %{slots: slots, inputs: inputs, kind: kind})
  end

  defp loop([], placed, _t, _ctx), do: placed

  defp loop(pending, placed, t, ctx) do
    {pending, placed} = start_all(pending, placed, t, ctx)

    case for({_id, {_stream, _s, e}} <- placed, is_number(e), e > t, do: e) do
      _ when pending == [] -> placed
      [] -> placed
      ends -> loop(pending, placed, Enum.min(ends), ctx)
    end
  end

  defp start_all(pending, placed, t, ctx) do
    {rest, placed, started} =
      Enum.reduce(pending, {[], placed, false}, fn row, {rest, placed, started} ->
        if startable?(row, placed, t, ctx.slots) do
          end_at = finish(t, row.open, speed(row, ctx.slots, ctx.inputs, ctx.kind))
          {rest, Map.put(placed, row.id, {row.stream, t, end_at}), true}
        else
          {[row | rest], placed, started}
        end
      end)

    rest = Enum.reverse(rest)
    if started, do: start_all(rest, placed, t, ctx), else: {rest, placed}
  end

  defp startable?(row, placed, t, slots) do
    running = Enum.count(placed, fn {_id, {stream, _s, e}} -> stream == row.stream and e > t end)

    running < slots[row.stream] and
      Enum.all?(row.deps, fn dep -> match?({_, _, e} when e <= t, placed[dep]) end)
  end

  defp finish(_t, _open, speed) when speed <= 0, do: :infinity
  defp finish(t, open, speed), do: t + open / speed

  defp chain(_rows, placed) when map_size(placed) == 0, do: []

  defp chain(rows, placed) do
    by_id = Map.new(rows, &{&1.id, &1})
    done = for row <- rows, placed[row.id] != nil, is_number(elem(placed[row.id], 2)), do: row.id

    case done do
      [] -> []
      ids -> walk(Enum.max_by(ids, &elem(placed[&1], 2)), by_id, placed, [])
    end
  end

  defp walk(id, by_id, placed, acc) do
    {stream, start, _end} = placed[id]

    through =
      cond do
        start == 0 -> nil
        dep = Enum.find(by_id[id].deps, &(elem(placed[&1], 2) == start)) -> dep
        true -> holder(by_id, placed, id, stream, start)
      end

    if through, do: walk(through, by_id, placed, [id | acc]), else: [id | acc]
  end

  defp holder(by_id, placed, id, stream, start) do
    by_id
    |> Map.keys()
    |> Enum.sort()
    |> Enum.find(fn other ->
      other != id and match?({^stream, _, e} when e == start, placed[other])
    end)
  end

  defp held(row, inputs) do
    Enum.find(inputs.holds, fn target ->
      target == "change:" <> row.id or target == "stream:" <> row.stream or
        (String.starts_with?(target, "limit:") and not String.contains?(target, "@"))
    end)
  end

  defp streams(rows, slots, changes, inputs) do
    for {stream, rows} <- Enum.group_by(rows, & &1.stream), into: %{} do
      ids = Enum.map(rows, & &1.id)
      rates = inputs.rates[stream] || %{}

      {stream,
       Map.merge(
         %{
           slots: slots[stream],
           median: rates[:median],
           p20: rates[:p20],
           open: rows |> Enum.map(& &1.open) |> Enum.sum()
         },
         ends(Enum.map(ids, &changes[&1]))
       )}
    end
  end

  defp milestones(rows, changes) do
    for {name, rows} <- Enum.group_by(rows, & &1.milestone), name != nil, into: %{} do
      {name, ends(Enum.map(rows, &changes[&1.id]))}
    end
  end

  defp ends(changes),
    do: %{end: latest(changes, :end), late_end: latest(changes, :late_end)}

  defp latest(changes, key) do
    case for(%{^key => value} <- changes, value != nil, do: value) do
      [] -> nil
      values -> Enum.max(values)
    end
  end
end
