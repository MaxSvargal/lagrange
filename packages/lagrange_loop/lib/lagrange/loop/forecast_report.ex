defmodule Lagrange.Loop.ForecastReport do
  @moduledoc """
  The forecast of a checkout as the reporter sends it and the command
  prints it (`coding-loop/FR-936`). `current/2` recomputes
  `Lagrange.Loop.Forecast` when the base commit changed or the file is an
  hour old, keeps it in `.git/gatehouse/forecast.json` and returns the
  file's content; a failed computation keeps the last file. `read/1` only
  reads the file.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metrics, Rate, Roadmap}
  alias Gatehouse.OpenSpec.Metrics.History
  alias Lagrange.Loop.{Config, Forecast, Git, Tasks, Watch}
  alias Lagrange.Loop.Store.Hold

  @max_age_s 3600
  @file_name "forecast.json"

  @doc """
  The forecast file of `root`, refreshed when due. `:now` (a `DateTime`),
  `:rates` (a function returning `Gatehouse.OpenSpec.Rate.figures/2`),
  `:limit` (the turn limit) and `:holds` (`{targets, all_since}`) replace
  their sources.
  """
  @spec current(Path.t(), keyword()) :: map() | nil
  def current(root, opts \\ []) do
    kept = read(root)
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    base = commit(root)

    if due?(kept, base, now) and base != nil do
      try do
        write(root, compute(root, base, now, opts))
      rescue
        _ -> kept
      end
    end

    read(root)
  end

  @doc "The forecast file of `root`, or `nil` when there is none."
  @spec read(Path.t()) :: map() | nil
  def read(root) do
    with path when is_binary(path) <- path(root),
         {:ok, text} <- File.read(path),
         {:ok, %{} = map} <- JSON.decode(text) do
      map
    else
      _ -> nil
    end
  end

  @doc "The forecast file's content `kept` as text: the repository's end, then each change by rank."
  @spec text(map()) :: String.t()
  def text(%{"computed" => computed, "forecast" => forecast}) do
    changes =
      for {id, c} <- Enum.sort_by(forecast["changes"], fn {id, c} -> {c["rank"], id} end) do
        when_ =
          if c["start"],
            do: "day #{c["start"]} to #{c["end"]} (late #{c["late_end"]})",
            else: c["reason"]

        "#{id}: #{when_}#{if c["held"], do: ", held by #{c["held"]}", else: ""}"
      end

    Enum.join(
      [
        "Forecast of #{computed}: ends day #{forecast["repo"]["end"]}, late #{forecast["repo"]["late_end"]}"
        | changes
      ],
      "\n"
    )
  end

  defp path(root) do
    case Gatehouse.Events.path(root) do
      nil -> nil
      events -> Path.join(Path.dirname(events), @file_name)
    end
  end

  defp write(root, map), do: Gatehouse.AtomicFile.write!(path(root), JSON.encode!(map))

  defp commit(root), do: Git.commit(root, Gatehouse.Base.ref(root))

  defp due?(nil, _base, _now), do: true

  defp due?(%{"base" => kept, "computed" => computed}, base, now) do
    with {:ok, at, _} <- DateTime.from_iso8601(computed) do
      kept != base or DateTime.diff(now, at) >= @max_age_s
    else
      _ -> true
    end
  end

  defp due?(_other, _base, _now), do: true

  defp compute(root, base, now, opts) do
    config = Config.load(root)
    setting = Keyword.get(config, :forecast, [])
    days = Keyword.get(setting, :window_days, 28)
    roadmap = Roadmap.build(root)
    figures = rates(root, base, now, days, opts)
    {holds, all_since} = holds(root, opts)

    forecast =
      Forecast.run(rows(root, roadmap), %{
        rates: stream_rates(figures),
        repo: repo_rate(figures),
        wip: Map.new(Keyword.get(setting, :wip, %{})),
        limit: Keyword.get_lazy(opts, :limit, &Lagrange.Loop.Limits.limit/0),
        holds: holds,
        all_since: all_since
      })

    %{
      "computed" => DateTime.to_iso8601(DateTime.truncate(now, :second)),
      "base" => base,
      "window_days" => days,
      "forecast" => forecast
    }
  end

  defp rows(root, roadmap) do
    dangling = Enum.group_by(roadmap.dangling, &elem(&1, 0), &elem(&1, 1))

    ordered =
      roadmap.changes
      |> Enum.map(fn c ->
        %{id: c.id, priority: Tasks.priority(root, c.id), open: c.unmet_dependencies}
      end)
      |> Watch.start_order()
      |> Enum.map(& &1.id)

    by_id = Map.new(roadmap.changes, &{&1.id, &1})

    for id <- ordered, c = by_id[id] do
      %{
        id: id,
        status: c.status,
        stream: c.stream,
        milestone: c.milestone,
        open: c.tasks.total - c.tasks.ticked,
        total: c.tasks.total,
        deps: c.open_dependencies || [],
        unknown: Map.get(dangling, id, [])
      }
    end
  end

  defp rates(root, base, now, days, opts) do
    case opts[:rates] do
      fun when is_function(fun, 0) ->
        fun.()

      nil ->
        {:ok, history} = History.read(root, base)

        Rate.figures(
          %{
            history: history,
            events: Gatehouse.Events.decode(root),
            changes: Rate.changes(root),
            trailers: Rate.trailers(root, base)
          },
          days: days,
          now: now
        )
    end
  end

  defp stream_rates(figures) do
    Map.new(figures.streams, fn {stream, f} ->
      {stream, %{median: f.median, p20: f.p20, thin: f.thin, concurrency: f.same_day}}
    end)
  end

  defp repo_rate(figures) do
    weekly =
      figures.streams
      |> Map.values()
      |> Enum.map(& &1.weekly)
      |> Enum.zip_with(&Enum.sum/1)

    %{median: Metrics.quantile(weekly, 0.5), p20: Metrics.quantile(weekly, 0.2)}
  end

  defp holds(root, opts) do
    case opts[:holds] do
      {_targets, _since} = given ->
        given

      nil ->
        active = for h <- Ash.read!(Hold, action: :active), h.repo_root in [nil, root], do: h
        all = Enum.find(active, &(&1.target == "all"))

        {Enum.map(active, & &1.target),
         all && all.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()}
    end
  end
end
