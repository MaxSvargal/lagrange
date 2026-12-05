defmodule Gatehouse.OpenSpec.Rate do
  @moduledoc """
  The delivery rate of `verification/FR-1419`: the tasks that landed on the
  base in a window, from a lane or the loop, per stream of their change.
  `figures/2` is pure over the first-parent history, the events, the
  changes and the trailer pairs; `changes/1` and `trailers/2` read them.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Metadata, Metrics, Tasks}

  @thin 10

  @type inputs :: %{
          required(:history) => [Metrics.commit()],
          optional(:events) => [map()],
          optional(:changes) => %{String.t() => map()},
          optional(:trailers) => MapSet.t() | nil
        }

  @doc """
  The figures of the last `days:` (default 28) up to `now:`: per stream the
  counted `tasks`, the `weekly` counts, their `median` and 20th-percentile
  `p20`, the median changes landing on the same day (`same_day`), the
  `open` tasks of approved and in-progress changes, the pairs a loop turn
  names (`loop_turns`) and `thin`; and the ticks with no trailer.
  """
  @spec figures(inputs(), keyword()) :: map()
  def figures(inputs, opts \\ []) do
    days = Keyword.get(opts, :days, 28)
    now = Keyword.get(opts, :now, DateTime.utc_now())
    window = %{from: DateTime.add(now, -days * 86_400), to: now}
    changes = Map.get(inputs, :changes, %{})
    history = inputs.history

    commits = Enum.filter(history, &Metrics.within?(&1.at, window))
    reverted = for %{reverts: sha} <- commits, sha != nil, do: sha

    landed =
      for commit <- commits,
          commit.reverts == nil,
          not Enum.any?(reverted, &Metrics.same_sha?(&1, commit.sha)),
          {change, task} <- Enum.uniq(commit.ticks),
          do: {commit.at, change, task}

    landed = Enum.uniq_by(landed, fn {_, change, task} -> {change, task} end)
    turns = turns(Map.get(inputs, :events, []))

    streams =
      landed
      |> Enum.group_by(fn {_, change, _} -> stream(changes, change) end)
      |> Map.new(fn {stream, rows} -> {stream, stream_figures(rows, turns, window, days)} end)
      |> add_open(changes, window, days)

    %{
      window: window,
      days: days,
      streams: streams,
      untrailered: untrailered(commits, inputs[:trailers]),
      tasks: length(landed)
    }
  end

  @doc "Per change, active or archived: its `stream`, `status` and `open` task count."
  @spec changes(Path.t()) :: %{String.t() => map()}
  def changes(root) do
    for {dir, archived} <- [{"*", false}, {"archive/*", true}],
        meta <-
          Path.wildcard(Path.join([root, "openspec/changes", dir, ".openspec.yaml"]),
            match_dot: true
          ),
        into: %{} do
      folder = Path.dirname(meta)
      map = with {:ok, map} <- Metadata.parse(File.read!(meta)), do: map
      map = if is_map(map), do: map, else: %{}
      name = folder |> Path.basename() |> strip(archived)

      open =
        case File.read(Path.join(folder, "tasks.md")) do
          {:ok, body} -> Enum.count(Tasks.parse(body), &(&1.box != :ticked and &1.id != nil))
          _ -> 0
        end

      {name,
       %{
         stream: Metadata.text(map, "stream"),
         status: if(archived, do: "archived", else: Metadata.text(map, "status")),
         open: open
       }}
    end
  end

  defp strip(name, true), do: String.replace(name, ~r/^\d{4}-\d{2}-\d{2}-/, "")
  defp strip(name, false), do: name

  @doc "The `{change, task}` pairs the commits of `base` name in `Change:` and `Task:` trailers."
  @spec trailers(Path.t(), String.t()) :: MapSet.t()
  def trailers(root, base) do
    args = ["log", "--format=%x1e%(trailers:only,unfold)", base]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        for record <- String.split(out, "\x1e", trim: true),
            [_ | _] = changes <- [Regex.scan(~r/^Change:\s*(\S+)/m, record)],
            [_ | _] = tasks <- [Regex.scan(~r/^Task:\s*(\S+)/m, record)],
            {[_, change], [_, task]} <- Enum.zip(changes, tasks),
            into: MapSet.new(),
            do: {change, task}

      _ ->
        MapSet.new()
    end
  end

  defp stream(changes, change), do: named(changes[change])

  defp named(%{stream: stream}) when is_binary(stream) and stream != "", do: stream
  defp named(_change), do: "none"

  defp turns(events) do
    for %{"kind" => "loop_turn"} = e <- events,
        change = e["change"] || get_in(e, ["data", "change"]),
        task = e["task"] || get_in(e, ["data", "task"]),
        is_binary(change) and is_binary(task),
        into: MapSet.new(),
        do: {change, task}
  end

  defp stream_figures(rows, turns, window, days) do
    weekly = weekly(rows, window, days)

    same_day =
      rows
      |> Enum.group_by(fn {at, _, _} -> DateTime.to_date(at) end, fn {_, change, _} -> change end)
      |> Enum.map(fn {_, list} -> list |> Enum.uniq() |> length() end)

    %{
      tasks: length(rows),
      weekly: weekly,
      median: Metrics.quantile(weekly, 0.5),
      p20: Metrics.quantile(weekly, 0.2),
      same_day: Metrics.quantile(same_day, 0.5),
      open: 0,
      loop_turns: Enum.count(rows, fn {_, change, task} -> {change, task} in turns end),
      thin: length(rows) < @thin
    }
  end

  defp weekly(rows, window, days) do
    weeks = max(div(days, 7), 1)

    for i <- 0..(weeks - 1) do
      from = DateTime.add(window.from, i * 7 * 86_400)
      to = DateTime.add(from, 7 * 86_400)

      Enum.count(rows, fn {at, _, _} ->
        DateTime.compare(at, from) != :lt and DateTime.compare(at, to) == :lt
      end)
    end
  end

  defp add_open(streams, changes, window, days) do
    open =
      for {_name, %{status: status, open: n} = change} <- changes,
          status in ["approved", "in-progress"],
          reduce: %{} do
        acc -> Map.update(acc, named(change), n, &(&1 + n))
      end

    base = Map.new(open, fn {stream, _} -> {stream, empty(window, days)} end)

    base
    |> Map.merge(streams)
    |> Map.new(fn {stream, figures} -> {stream, %{figures | open: Map.get(open, stream, 0)}} end)
  end

  defp empty(window, days) do
    %{
      tasks: 0,
      weekly: weekly([], window, days),
      median: nil,
      p20: nil,
      same_day: nil,
      open: 0,
      loop_turns: 0,
      thin: true
    }
  end

  defp untrailered(_commits, nil), do: nil

  defp untrailered(commits, trailers) do
    Enum.count(commits, fn commit ->
      commit.reverts == nil and
        Enum.any?(commit.ticks, &(not MapSet.member?(trailers, &1)))
    end)
  end
end
