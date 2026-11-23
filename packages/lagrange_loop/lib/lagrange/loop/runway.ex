defmodule Lagrange.Loop.Runway do
  @moduledoc """
  The runway of a repository (`coding-loop/FR-755`): the open tasks of its
  startable changes times the median task minutes of the last 14 days,
  over its lanes, per lane kind where kinds are declared. While it is
  under `loop: [orchestrator: [runway_hours:]]` one `runway` item
  addressed to the orchestrator names it, the drafts awaiting approval and
  the person items; the item closes once the runway has held at or above
  the setting for 10 minutes. Each change of the figure is a `runway` event.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Item}

  @days 14
  @fewest 10
  @default_minutes 30
  @calm 600

  @doc """
  One tick of the runway of `root` over the watch's `rows`. `ctx` holds
  `:lanes`, `:held` (the held changes), `:person_items` (change to reason)
  and `:now`.
  """
  @spec tick(Path.t(), [map()], keyword(), map()) :: map()
  def tick(root, rows, config, ctx) do
    setting = config[:orchestrator][:runway_hours]
    runway = compute(root, rows, ctx)
    record(root, runway)
    key = "runway:" <> root

    cond do
      is_nil(setting) -> Inbox.close(root, key)
      runway.hours < setting -> low(root, key, reason(runway, rows, ctx, setting))
      true -> calm(root, key, ctx.now)
    end

    runway
  end

  @doc "The runway of `root`: `%{hours:, tasks:, median:, lanes:, kinds:}`, `kinds` nil without declared kinds."
  @spec compute(Path.t(), [map()], map()) :: map()
  def compute(root, rows, ctx) do
    median = median_minutes(root, ctx.now)
    lanes = max(ctx[:lanes] || 1, 1)
    startable = Enum.filter(rows, &startable?(&1, ctx))

    hours = fn rows ->
      Float.round(Enum.sum(Enum.map(rows, & &1.tasks)) * median / 60 / lanes, 1)
    end

    kinds =
      if Enum.any?(rows, &is_binary(&1[:lane_kind])) do
        by_kind = Enum.group_by(startable, &(&1[:lane_kind] || "feature"))
        Map.new(["feature", "hardening"], &{&1, hours.(Map.get(by_kind, &1, []))})
      end

    %{
      hours: hours.(startable),
      tasks: Enum.sum(Enum.map(startable, & &1.tasks)),
      median: median,
      lanes: lanes,
      kinds: kinds
    }
  end

  defp startable?(row, ctx) do
    row.status == "approved" and row.open == [] and row.dangling == [] and
      row.person in [nil, []] and not Map.has_key?(ctx[:person_items] || %{}, row.id) and
      not Map.has_key?(ctx[:held] || %{}, row.id)
  end

  defp median_minutes(root, now) do
    since = DateTime.add(now, -@days * 86_400, :second)

    events =
      Event
      |> Ash.Query.filter(
        repo_root == ^root and kind in ["task_started", "closed"] and inserted_at >= ^since and
          inserted_at <= ^now
      )
      |> Ash.Query.sort(inserted_at: :asc, seq: :asc)
      |> Ash.read!()

    {minutes, _} =
      Enum.reduce(events, {[], %{}}, fn
        %{kind: "task_started"} = e, {acc, open} ->
          {acc, Map.put(open, {e.change, e.data["task"]}, e.inserted_at)}

        e, {acc, open} ->
          case Map.pop(open, {e.change, e.data["task"]}) do
            {nil, open} -> {acc, open}
            {at, open} -> {[DateTime.diff(e.inserted_at, at, :second) / 60 | acc], open}
          end
      end)

    if length(minutes) < @fewest do
      @default_minutes
    else
      sorted = Enum.sort(minutes)
      Enum.at(sorted, div(length(sorted), 2))
    end
  end

  defp record(root, runway) do
    last =
      Event
      |> Ash.Query.filter(repo_root == ^root and kind == "runway")
      |> Ash.Query.sort(inserted_at: :desc, seq: :desc)
      |> Ash.read_first!()

    data = %{"hours" => runway.hours, "kinds" => runway.kinds}

    if is_nil(last) or last.data["hours"] != data["hours"] or last.data["kinds"] != data["kinds"],
      do: Ash.create!(Event, %{repo_root: root, kind: "runway", data: data}, action: :record)
  end

  defp low(root, key, reason) do
    case open_item(root, key) do
      nil ->
        Inbox.open(root, %{kind: "runway", addressee: "orchestrator", key: key, reason: reason})

      item ->
        if item.reason != reason or item.data["above_since"],
          do: Ash.update!(item, %{reason: reason, data: %{}}, action: :fold)
    end
  end

  # At or above the setting: the item closes after the calm period.
  defp calm(root, key, now) do
    with %Item{} = item <- open_item(root, key) do
      case item.data["above_since"] do
        nil ->
          Ash.update!(item, %{data: %{"above_since" => DateTime.to_iso8601(now)}}, action: :fold)

        text ->
          {:ok, since, _} = DateTime.from_iso8601(text)

          if DateTime.diff(now, since, :second) >= @calm,
            do: Ash.update!(item, %{}, action: :close)
      end
    end
  end

  defp open_item(root, key),
    do:
      Item
      |> Ash.Query.for_read(:keyed, %{repo_root: root, key: key})
      |> Ash.Query.filter(is_nil(closed_at))
      |> Ash.read_first!()

  defp reason(runway, rows, ctx, setting) do
    kinds =
      if runway.kinds,
        do:
          "; " <> Enum.map_join(Enum.sort(runway.kinds), ", ", fn {k, h} -> "#{k} #{h} hours" end),
        else: ""

    drafts =
      for(r <- rows, r.status == "draft", do: "#{r.id} (#{r.tasks} tasks)")
      |> list("none")

    tasks = Map.new(rows, &{&1.id, &1.tasks})

    person =
      (ctx[:person_items] || %{})
      |> Enum.sort_by(fn {change, _} -> {-Map.get(tasks, change, 0), change} end)
      |> Enum.map(fn {change, why} ->
        "#{change} (unblocks #{Map.get(tasks, change, 0)} tasks): #{why}"
      end)
      |> list("none")

    "runway #{runway.hours} hours of #{setting} (#{runway.tasks} open tasks, median #{round(runway.median)} minutes, " <>
      "#{runway.lanes} lanes)#{kinds}; plan the next window; drafts awaiting approval: #{drafts}; " <>
      "person items: #{person}"
  end

  defp list([], none), do: none
  defp list(items, _none), do: Enum.join(items, ", ")
end
