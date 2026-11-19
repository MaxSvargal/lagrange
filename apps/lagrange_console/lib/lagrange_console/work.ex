defmodule LagrangeConsole.Work do
  @moduledoc """
  What runs where (`monitoring-console/FR-001`, `FR-008`, `FR-010`): each
  source with its actors (a loop per repository, an orchestrator session,
  the heavy-run seat, the deployer) and their running runs, soonest
  expected end first, each end its start plus the reporting host's
  `seat.median` of its kind; the land queue of each repository.
  """
  @runs %{
    "loop.task_run" => {:task, "task"},
    "gate.run" => {:check, "check"},
    "agent.run" => {:sub, "subagent"},
    "deploy.run" => {:deploy, "deploy"},
    "seat.run" => {:check, "check"}
  }
  @shown 5

  @doc "The subject kinds the model reads."
  @spec kinds() :: [String.t()]
  def kinds, do: Map.keys(@runs) ++ ~w(seat.median loop.slots land.entry)

  @doc "The run subject kinds."
  @spec run_kinds() :: [String.t()]
  def run_kinds, do: Map.keys(@runs)

  @doc "How many runs an actor shows before folding the rest."
  @spec shown() :: pos_integer()
  def shown, do: @shown

  @doc "Every source with its actors and runs at `now`, narrowed to `scope` (a repository or `nil`)."
  @spec machines([struct()], [struct()], String.t() | nil, DateTime.t()) :: [map()]
  def machines(sources, states, scope, now) do
    medians = medians(states)

    slots =
      for %{subject_kind: "loop.slots"} = s <- states,
          into: %{},
          do: {{s.source_id, last(s.subject_key)}, s.value["slots"]}

    runs = states |> Enum.filter(&running?/1) |> Enum.map(&run(&1, medians))
    by_source = Enum.group_by(runs, & &1.source_id)

    for source <- sources,
        actors = actors(Map.get(by_source, source.id, []), source, slots, scope),
        scope == nil or actors != [] do
      %{source: source, status: status(source, now), actors: actors}
    end
  end

  @doc "`online`, `late` (a batch is overdue), `offline` or `never` for `source` at `now`."
  @spec status(struct(), DateTime.t()) :: :online | :late | :offline | :never
  def status(%{last_received_at: nil}, _now), do: :never

  def status(source, now) do
    case Lagrange.Observability.source_status(source, now) do
      :offline ->
        :offline

      :online ->
        if DateTime.diff(now, source.last_received_at) > 2 * source.interval_seconds,
          do: :late,
          else: :online
    end
  end

  defp running?(%{subject_kind: kind, value: value}),
    do: Map.has_key?(@runs, kind) and value["status"] == "running"

  defp run(state, medians) do
    {kind, median_kind} = Map.fetch!(@runs, state.subject_kind)
    v = state.value
    since = parse(v["since"])
    median = Map.get(medians, {state.source_id, v["kind"] || median_kind})

    %{
      id: state.subject_key,
      kind: kind,
      repo: v["repo"],
      label: label(state.subject_kind, v),
      step: v["step"],
      actor: actor(state.subject_kind, v),
      source_id: state.source_id,
      since: since,
      ends_at: if(since && median, do: DateTime.add(since, round(median)))
    }
  end

  defp label("loop.task_run", v),
    do: Enum.join(Enum.reject([v["change"], v["task"]], &is_nil/1), " ")

  defp label("gate.run", v),
    do: Enum.join(Enum.reject([v["gate"], v["change"] || v["lane"]], &is_nil/1), " ")

  defp label("deploy.run", v),
    do: Enum.join(Enum.reject([v["app"] || v["repo"], v["target"]], &is_nil/1), " to ")

  defp label(_kind, v), do: v["label"] || v["change"] || v["kind"] || "run"

  defp actor("agent.run", v), do: {:orchestrator, v["session"]}
  defp actor("deploy.run", _v), do: {:deployer, nil}
  defp actor("seat.run", _v), do: {:seat, nil}
  defp actor(_kind, v), do: {:loop, v["repo"]}

  defp actors(runs, source, slots, scope) do
    idle = for {{source_id, repo}, _n} <- slots, source_id == source.id, do: {{:loop, repo}, []}

    idle
    |> Map.new()
    |> Map.merge(Enum.group_by(runs, & &1.actor))
    |> Enum.map(fn {{type, key} = actor, all} ->
      shown = if scope, do: Enum.filter(all, &(&1.repo == scope)), else: all
      serves? = scope == nil or shown != [] or (type == :loop and key == scope)

      %{
        type: type,
        key: key,
        actor: actor,
        serves?: serves?,
        slots: if(type == :loop, do: Map.get(slots, {source.id, key})),
        runs: Enum.sort_by(shown, &order/1)
      }
    end)
    |> Enum.filter(& &1.serves?)
    |> Enum.sort_by(&{type_order(&1.type), &1.key || ""})
  end

  defp order(%{ends_at: nil, since: since}), do: {1, unix(since)}
  defp order(%{ends_at: ends_at}), do: {0, DateTime.to_unix(ends_at)}

  defp unix(nil), do: 0
  defp unix(at), do: DateTime.to_unix(at)

  defp type_order(type),
    do: Enum.find_index([:loop, :orchestrator, :seat, :deployer], &(&1 == type))

  @doc "Each source's seat median per run kind, in seconds."
  @spec medians([struct()]) :: %{{String.t(), String.t()} => number()}
  def medians(states) do
    for %{subject_kind: "seat.median", value: %{"seconds" => s}} = state <- states,
        is_number(s),
        into: %{},
        do: {{state.source_id, last(state.subject_key)}, s}
  end

  defp last(key), do: key |> String.split("/") |> List.last()

  @doc """
  Each repository's land queue: the entry being landed with its step and that
  step's expected end, and the count queued behind it.
  """
  @spec land([struct()], String.t() | nil) :: [map()]
  def land(states, scope) do
    medians = medians(states)

    states
    |> Enum.filter(
      &(&1.subject_kind == "land.entry" and &1.value["status"] in ["landing", "queued"])
    )
    |> Enum.map(fn s ->
      [repo, branch] = String.split(s.subject_key, "/", parts: 2)
      step_at = parse(s.value["step_at"])
      median = s.value["step"] && Map.get(medians, {s.source_id, s.value["step"]})

      Map.merge(s.value, %{
        "repo" => repo,
        "branch" => branch,
        "ends_at" => if(step_at && median, do: DateTime.add(step_at, round(median)))
      })
    end)
    |> Enum.filter(&(scope == nil or &1["repo"] == scope))
    |> Enum.group_by(& &1["repo"])
    |> Enum.map(fn {repo, entries} ->
      entries = Enum.sort_by(entries, & &1["position"])

      %{
        repo: repo,
        landing: Enum.find(entries, &(&1["status"] == "landing")),
        queued: Enum.filter(entries, &(&1["status"] == "queued"))
      }
    end)
    |> Enum.sort_by(& &1.repo)
  end

  @doc """
  The runs of the last `hours`: each running subject now, and each run
  subject that changed in the window, with its start, its end (`nil` while
  running) and its expected end.
  """
  @spec timeline([struct()], [struct()], pos_integer(), String.t() | nil, DateTime.t()) :: [map()]
  def timeline(changes, states, hours, scope, now) do
    from = DateTime.add(now, -hours * 3600)
    medians = medians(states)

    ended =
      for %{to: %{"status" => "closed"}, from: %{"status" => "running"} = value} = c <- changes,
          Map.has_key?(@runs, c.subject_kind),
          do: {{c.subject_kind, c.subject_key}, {value, c.source_id, c.changed_at}}

    running =
      for %{value: %{"status" => "running"} = value} = s <- states,
          Map.has_key?(@runs, s.subject_kind),
          do: {{s.subject_kind, s.subject_key}, {value, s.source_id, nil}}

    (ended ++ running)
    |> Map.new()
    |> Enum.map(fn {{kind, key}, {value, source_id, ended_at}} ->
      state = %{subject_kind: kind, subject_key: key, value: value, source_id: source_id}
      Map.put(run(state, medians), :ended_at, ended_at)
    end)
    |> Enum.filter(
      &(&1.since != nil and (scope == nil or &1.repo == scope) and
          (&1.ended_at == nil or DateTime.after?(&1.ended_at, from)))
    )
    |> Enum.sort_by(&{&1.source_id, &1.actor, unix(&1.since)})
  end

  defp parse(nil), do: nil

  defp parse(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp parse(_other), do: nil

  @doc "The repositories named by `states`, for the project switch."
  @spec projects([struct()]) :: [String.t()]
  def projects(states) do
    states
    |> Enum.flat_map(fn s ->
      case s.subject_kind do
        kind when kind in ["openspec.change", "land.entry"] ->
          [s.subject_key |> String.split("/") |> hd()]

        "loop.slots" ->
          [last(s.subject_key)]

        _ ->
          [s.value["repo"]]
      end
    end)
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.uniq()
    |> Enum.sort()
  end
end
