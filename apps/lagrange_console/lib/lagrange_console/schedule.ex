defmodule LagrangeConsole.Schedule do
  @moduledoc """
  The schedule of changes (`monitoring-console/FR-003`, design D3): each
  change's estimate, tokens spent, start and forecast end from its
  repository's actual-to-estimate ratio and pace, waiting, ready and stale
  marks, its dependency links and each repository's critical path.
  """

  @done ~w(archived verified)
  @pace_days 14
  @day 86_400

  @doc "Whether `status` is finished."
  @spec done?(String.t() | nil) :: boolean()
  def done?(status), do: status in @done

  @doc "A turn event's tokens: input, cache written, cache read and output."
  @spec tokens(map()) :: number()
  def tokens(%{data: data}),
    do: Enum.sum(for key <- ~w(input cache_write cache_read output), do: number(data[key]))

  @doc """
  The repositories of `changes` (the `openspec.change` states) with their
  rows ordered by start, links, ratio, pace and counts, given the turn
  events `turns`; `stale_days` marks a change that long in its status.
  """
  @spec build([struct()], [map()], DateTime.t(), keyword()) :: [map()]
  def build(changes, turns, now, opts \\ []) do
    stale = Keyword.get(opts, :stale_days, 7)
    spent = spent(turns)

    changes
    |> Enum.map(&change(&1, spent, now, stale))
    |> Enum.group_by(& &1.repo)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {repo, rows} -> repo(repo, rows, turns, now) end)
  end

  defp spent(turns) do
    turns
    |> Enum.group_by(&{&1.repo, &1.change})
    |> Map.new(fn {key, events} ->
      {key, %{tokens: Enum.sum(Enum.map(events, &tokens/1)), first: hd(events).at}}
    end)
  end

  defp change(state, spent, now, stale) do
    [repo, name] = String.split(state.subject_key, "/", parts: 2)
    value = state.value
    since = time(value["status_since"]) || state.changed_at
    days = DateTime.diff(now, since) / @day
    used = spent[{repo, name}] || %{tokens: 0, first: nil}

    used =
      if is_number(value["spent_tokens"]),
        do: %{used | tokens: max(value["spent_tokens"], used.tokens)},
        else: used

    %{
      name: name,
      repo: repo,
      status: value["status"] || "draft",
      level: value["level"],
      approved_by: value["approved_by"],
      ticked: value["ticked"] || 0,
      total: value["total"] || 0,
      estimate: number(value["estimate"]),
      depends_on: value["depends_on"] || [],
      since: since,
      days: days,
      spent: used.tokens,
      first: used.first,
      stale?: not done?(value["status"]) and days > stale
    }
  end

  defp repo(repo, rows, turns, now) do
    ratio = ratio(rows)
    pace = pace(rows, Enum.filter(turns, &(&1.repo == repo)), now)
    by_name = Map.new(rows, &{&1.name, &1})
    placed = Enum.reduce(rows, %{}, &place(&1.name, by_name, &2, ratio, pace, now, []))

    rows =
      for row <- rows do
        place = placed[row.name]
        deps = Enum.filter(row.depends_on, &Map.has_key?(by_name, &1))
        blockers = Enum.reject(deps, &done?(by_name[&1].status))
        open? = not done?(row.status) and row.status != "in-progress"

        Map.merge(row, place, fn _key, _row, placed -> placed end)
        |> Map.merge(%{
          deps_open: Enum.reject(deps, &(by_name[&1].status == "archived")),
          blockers: if(open?, do: blockers, else: []),
          waiting?: open? and blockers != [],
          ready?: open? and blockers == [],
          actual_ratio: actual_ratio(row)
        })
      end

    critical = critical(rows, Map.new(rows, &{&1.name, &1}))
    rows = Enum.map(rows, &Map.put(&1, :critical?, MapSet.member?(critical, &1.name)))

    %{
      repo: repo,
      ratio: ratio,
      pace: pace,
      rows: Enum.sort_by(rows, &{&1.start == nil, unix(&1.start), unix(&1.end)}),
      links: links(rows, critical),
      counts: Enum.frequencies_by(rows, & &1.status),
      ticked: Enum.sum(Enum.map(rows, & &1.ticked)),
      total: Enum.sum(Enum.map(rows, & &1.total)),
      last_end: rows |> Enum.reject(&done?(&1.status)) |> Enum.map(& &1.end) |> latest()
    }
  end

  defp ratio(rows) do
    finished = Enum.filter(rows, &(done?(&1.status) and &1.spent > 0 and &1.estimate > 0))
    estimate = Enum.sum(Enum.map(finished, & &1.estimate))
    if estimate > 0, do: Enum.sum(Enum.map(finished, & &1.spent)) / estimate, else: 1.0
  end

  defp pace(rows, turns, now) do
    from = DateTime.add(now, -@pace_days * @day)
    ends = Map.new(rows, &{&1.name, if(done?(&1.status), do: &1.since, else: now)})

    {tokens, days} =
      turns
      |> Enum.filter(&(DateTime.compare(&1.at, from) != :lt and Map.has_key?(ends, &1.change)))
      |> Enum.group_by(& &1.change)
      |> Enum.reduce({0, 0}, fn {change, events}, {tokens, days} ->
        span = max(DateTime.diff(ends[change], hd(events).at) / @day, 0)
        {tokens + Enum.sum(Enum.map(events, &tokens/1)), days + span}
      end)

    if days > 0, do: tokens / days
  end

  defp place(name, by_name, placed, ratio, pace, now, path) do
    row = by_name[name]

    cond do
      Map.has_key?(placed, name) or row == nil or name in path ->
        placed

      done?(row.status) ->
        Map.put(placed, name, %{
          start: row.first || row.since,
          end: row.since,
          projected: row.spent
        })

      row.status == "in-progress" ->
        projected = max(row.estimate * ratio, row.spent)
        left = projected - row.spent

        Map.put(placed, name, %{
          start: row.first || row.since,
          end: ahead(now, left, pace),
          projected: projected
        })

      true ->
        deps = Enum.filter(row.depends_on, &Map.has_key?(by_name, &1))

        placed =
          Enum.reduce(deps, placed, &place(&1, by_name, &2, ratio, pace, now, [name | path]))

        ends = for dep <- deps, placed[dep] && placed[dep].end, do: placed[dep].end
        start = latest([now | ends])
        projected = row.estimate * ratio

        Map.put(placed, name, %{
          start: start,
          end: ahead(start, projected, pace),
          projected: projected
        })
    end
  end

  defp ahead(_from, _tokens, nil), do: nil
  defp ahead(from, tokens, pace), do: DateTime.add(from, round(tokens / pace * @day))

  defp actual_ratio(%{estimate: estimate} = row) when estimate > 0 do
    cond do
      done?(row.status) and row.spent > 0 ->
        row.spent / estimate

      row.status == "in-progress" and row.ticked > 0 and row.total > 0 ->
        row.spent / (estimate * row.ticked / row.total)

      true ->
        nil
    end
  end

  defp actual_ratio(_row), do: nil

  defp critical(rows, by_name) do
    open = Enum.filter(rows, &(not done?(&1.status) and &1.end != nil))

    case open do
      [] -> MapSet.new()
      _ -> walk(Enum.max_by(open, &unix(&1.end)), by_name, MapSet.new())
    end
  end

  defp walk(row, by_name, set) do
    set = MapSet.put(set, row.name)

    setters =
      for dep <- row.depends_on,
          d <- [by_name[dep]],
          d != nil and not done?(d.status) and d.end != nil and
            DateTime.compare(d.end, row.start) == :eq and
            not MapSet.member?(set, dep),
          do: d

    case setters do
      [] -> set
      _ -> walk(Enum.max_by(setters, &unix(&1.end)), by_name, set)
    end
  end

  defp links(rows, critical) do
    names = MapSet.new(rows, & &1.name)

    for row <- rows, dep <- row.depends_on, MapSet.member?(names, dep) do
      %{
        from: dep,
        to: row.name,
        critical?: MapSet.member?(critical, dep) and MapSet.member?(critical, row.name)
      }
    end
  end

  defp latest(times), do: times |> Enum.reject(&is_nil/1) |> Enum.max(DateTime, fn -> nil end)

  defp unix(nil), do: 0
  defp unix(at), do: DateTime.to_unix(at)

  defp time(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _offset} -> at
      _error -> nil
    end
  end

  defp time(_value), do: nil

  defp number(value) when is_number(value), do: value
  defp number(_value), do: 0
end
