defmodule LagrangeConsole.Work do
  @moduledoc """
  What runs where (`monitoring-console/FR-001`, `FR-008`, `FR-010`): each
  source with its actors (a loop per repository, an orchestrator session
  with its lanes, the heavy-run seat, the deployer) and their running runs,
  soonest expected end first, each end its start plus the reporting host's
  `seat.median` of its kind, or for a lane's gate its `gate.median`; a lane
  idle for 2 hours is gone. The land queue of each repository.
  """

  alias LagrangeConsole.Projects

  @runs %{
    "loop.task_run" => {:task, "task"},
    "gate.run" => {:check, "check"},
    "agent.run" => {:sub, "subagent"},
    "deploy.run" => {:deploy, "deploy"},
    "seat.run" => {:check, "check"},
    "lane.run" => {:check, "check"}
  }
  @shown 5
  @lane_idle_seconds 2 * 3600

  @doc "The subject kinds the model reads."
  @spec kinds() :: [String.t()]
  def kinds, do: Map.keys(@runs) ++ ~w(seat.median gate.median loop.slots land.entry)

  @doc "The run subject kinds."
  @spec run_kinds() :: [String.t()]
  def run_kinds, do: Map.keys(@runs)

  @doc "How many runs an actor shows before folding the rest."
  @spec shown() :: pos_integer()
  def shown, do: @shown

  @doc """
  Every machine with its actors and runs at `now`, narrowed to `scope` (a
  repository or `nil`). Sources on one host are one machine: `seen` maps a
  source id to the `host` and `repos` its records name, and a source without
  a host is a machine of its own. A machine lists a loop per repository it
  runs, every known repository on a loop host, and its warm-slot pools.
  """
  @spec machines([struct()], [struct()], String.t() | nil, DateTime.t(), map()) :: [map()]
  def machines(sources, states, scope, now, seen \\ %{}) do
    medians = medians(states)
    known = projects(states, seen)

    pools =
      for %{subject_kind: "loop.slots"} = s <- states,
          do: %{source_id: s.source_id, repo: last(s.subject_key), slots: s.value["slots"]}

    runs =
      states
      |> Enum.filter(&(running?(&1) and live?(&1, now)))
      |> Enum.map(&run(&1, medians))

    sources
    |> Enum.group_by(&host(&1, seen))
    |> Enum.map(fn {host, members} ->
      ids = MapSet.new(members, & &1.id)
      mine = &MapSet.member?(ids, &1.source_id)
      here = seen_repos(members, seen)
      loops = if Enum.any?(members, &(&1.kind == :loop_host)), do: known, else: []

      repos =
        pools
        |> Enum.filter(mine)
        |> Enum.map(& &1.repo)
        |> Enum.concat(loops)
        |> Enum.concat(here)
        |> Enum.uniq()

      primary = Enum.max_by(members, &{received(&1), -String.length(&1.name)})

      %{
        name: members |> Enum.map(& &1.name) |> Enum.min_by(&{String.length(&1), &1}),
        host: with({:host, name} <- host, do: name, else: (_ -> nil)),
        sources: members,
        source: primary,
        status: members |> Enum.map(&status(&1, now)) |> Enum.min_by(&status_order/1),
        actors: actors(Enum.filter(runs, mine), repos, here, slots(pools, mine), scope),
        pools: pools |> Enum.filter(mine) |> Enum.filter(&Projects.in?(scope, &1.repo))
      }
    end)
    |> Enum.filter(&(scope == nil or &1.actors != []))
    |> Enum.sort_by(& &1.name)
  end

  defp host(source, seen) do
    case get_in(seen, [source.id, :host]) do
      host when is_binary(host) and host != "" -> {:host, host |> String.split(".") |> hd()}
      _ -> {:source, source.id}
    end
  end

  defp seen_repos(members, seen),
    do: members |> Enum.flat_map(&(get_in(seen, [&1.id, :repos]) || [])) |> Enum.sort()

  defp received(%{last_received_at: nil}), do: 0
  defp received(%{last_received_at: at}), do: DateTime.to_unix(at, :microsecond)

  defp status_order(status),
    do: Enum.find_index([:online, :late, :offline, :never], &(&1 == status))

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

  defp live?(%{subject_kind: "lane.run", value: v}, now) do
    case parse(v["since"]) do
      nil -> false
      since -> v["gate"] != nil or DateTime.diff(now, since) < @lane_idle_seconds
    end
  end

  defp live?(_state, _now), do: true

  defp run(%{subject_kind: "lane.run", value: v} = state, medians) do
    since = parse(v["since"])
    median = v["gate"] && Map.get(medians, {state.source_id, v["gate"]})

    %{
      id: state.subject_key,
      kind: if(v["gate"], do: :check, else: :task),
      repo: v["repo"],
      label: v["change"] || v["lane"],
      step: v["gate"] || v["last"],
      actor: {:orchestrator, nil},
      source_id: state.source_id,
      since: since,
      ends_at: if(since && median, do: DateTime.add(since, round(median)))
    }
  end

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

  defp slots(pools, mine) do
    pools
    |> Enum.filter(mine)
    |> Enum.group_by(& &1.repo, & &1.slots)
    |> Map.new(fn {repo, counts} ->
      {repo, counts |> Enum.filter(&is_integer/1) |> Enum.sum()}
    end)
  end

  defp actors(runs, repos, seen, slots, scope) do
    idle = for repo <- repos, do: {{:loop, repo}, []}

    idle
    |> Map.new()
    |> Map.merge(Enum.group_by(runs, & &1.actor))
    |> Enum.map(fn {{type, key} = actor, all} ->
      shown = Enum.filter(all, &Projects.in?(scope, &1.repo))

      serves? =
        shown != [] or (type == :loop and Projects.in?(scope, key)) or
          (scope == nil and type != :loop)

      %{
        type: type,
        key: key,
        actor: actor,
        serves?: serves?,
        quiet?: type == :loop and all == [] and key not in seen,
        slots: if(type == :loop, do: Map.get(slots, key)),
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
    for %{subject_kind: kind, value: %{"seconds" => s}} = state <- states,
        kind in ["seat.median", "gate.median"],
        is_number(s),
        into: %{},
        do: {{state.source_id, last(state.subject_key)}, s}
  end

  defp last(key), do: key |> String.split("/") |> List.last()

  @recent_land_s 86_400

  @doc """
  Each repository's land queue: the entry being landed with its step and that
  step's expected end, the count queued behind it, the steps the landing
  entry passed with each one's time from its subject's `changes`, and the
  entries that left the queue in the 24 hours before `now`, newest first,
  each with its outcome (`monitoring-console/FR-022`).
  """
  @spec land([struct()], String.t() | nil, [struct()], DateTime.t()) :: [map()]
  def land(states, scope, changes \\ [], now \\ DateTime.utc_now()) do
    medians = medians(states)

    entries =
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
          "ends_at" => if(step_at && median, do: DateTime.add(step_at, round(median))),
          "state" => s
        })
      end)
      |> Enum.filter(&Projects.in?(scope, &1["repo"]))
      |> Enum.group_by(& &1["repo"])

    recent =
      changes
      |> Enum.filter(
        &(&1.subject_kind == "land.entry" and &1.to["status"] not in [nil, "landing", "queued"] and
            DateTime.diff(now, &1.changed_at) < @recent_land_s)
      )
      |> Enum.map(fn c ->
        [repo, branch] = String.split(c.subject_key, "/", parts: 2)

        %{
          repo: repo,
          branch: branch,
          outcome: c.to["status"],
          step: c.to["step"],
          finding: c.to["finding"],
          at: c.changed_at
        }
      end)
      |> Enum.filter(&Projects.in?(scope, &1.repo))
      |> Enum.sort_by(& &1.at, {:desc, DateTime})
      |> Enum.group_by(& &1.repo)

    (Map.keys(entries) ++ Map.keys(recent))
    |> Enum.uniq()
    |> Enum.map(fn repo ->
      mine = repo |> then(&Map.get(entries, &1, [])) |> Enum.sort_by(& &1["position"])
      landing = Enum.find(mine, &(&1["status"] == "landing"))

      %{
        repo: repo,
        landing: landing && Map.delete(landing, "state"),
        steps: if(landing, do: steps(landing["state"], changes), else: []),
        queued:
          mine |> Enum.filter(&(&1["status"] == "queued")) |> Enum.map(&Map.delete(&1, "state")),
        recent: Map.get(recent, repo, [])
      }
    end)
    |> Enum.sort_by(& &1.repo)
  end

  # The steps of the landing entry `state`, in order, from its changes since it
  # was queued: each step's start is the earliest time any of its values names,
  # its time the gap to the next step's start; the last step is the current one.
  defp steps(state, changes) do
    queued = parse(state.value["queued"])

    points =
      for c <- changes,
          c.subject_kind == "land.entry" and c.subject_key == state.subject_key and
            c.source_id == state.source_id,
          {value, at} <- [{c.from, parse((c.from || %{})["step_at"])}, {c.to, c.changed_at}],
          is_map(value) and value["status"] == "landing" and is_binary(value["step"]),
          at != nil and (queued == nil or not DateTime.before?(at, queued)),
          do: {value["step"], at}

    current = [{state.value["step"], parse(state.value["step_at"]) || state.changed_at}]

    starts =
      (points ++ current)
      |> Enum.reject(fn {step, _at} -> is_nil(step) end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.map(fn {step, ats} -> {step, Enum.min(ats, DateTime)} end)
      |> Enum.sort_by(&elem(&1, 1), DateTime)

    starts
    |> Enum.with_index()
    |> Enum.map(fn {{step, at}, i} ->
      current = step == state.value["step"]

      seconds =
        case Enum.at(starts, i + 1) do
          {_next, next_at} when not current -> DateTime.diff(next_at, at)
          _last_or_current -> nil
        end

      %{step: step, at: at, seconds: seconds, current: current}
    end)
  end

  @deploy_days 30

  @doc """
  The last `deploy.run` per target reported in the last 30 days, by target
  (`monitoring-console/FR-021`): its status (`running`, `ok` or `failed`), its
  release and the time its age counts from, the start while it runs and the
  end once it ended.
  """
  @spec deploys([struct()], String.t() | nil, DateTime.t()) :: [map()]
  def deploys(states, scope, now) do
    from = DateTime.add(now, -@deploy_days * 86_400)

    states
    |> Enum.filter(
      &(&1.subject_kind == "deploy.run" and DateTime.after?(&1.changed_at, from) and
          Projects.in?(scope, &1.value["repo"]))
    )
    |> Enum.group_by(&(&1.value["target"] || last(&1.subject_key)))
    |> Enum.map(fn {target, all} ->
      %{value: v, changed_at: changed_at} = Enum.max_by(all, & &1.changed_at, DateTime)
      at = if v["status"] == "running", do: v["since"], else: v["until"]

      %{target: target, status: v["status"], sha: v["sha"], at: parse(at) || changed_at}
    end)
    |> Enum.sort_by(& &1.target)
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
          live?(s, now),
          do: {{s.subject_kind, s.subject_key}, {value, s.source_id, nil}}

    (ended ++ running)
    |> Map.new()
    |> Enum.map(fn {{kind, key}, {value, source_id, ended_at}} ->
      state = %{subject_kind: kind, subject_key: key, value: value, source_id: source_id}
      Map.put(run(state, medians), :ended_at, ended_at)
    end)
    |> Enum.filter(
      &(&1.since != nil and Projects.in?(scope, &1.repo) and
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

  @doc "The repositories named by `states` and by the sources' records in `seen`, for the project switch."
  @spec projects([struct()], map()) :: [String.t()]
  def projects(states, seen \\ %{}) do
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
    |> Enum.concat(Enum.flat_map(seen, fn {_id, facts} -> facts[:repos] || [] end))
    |> Enum.filter(&(is_binary(&1) and &1 != ""))
    |> Enum.uniq()
    |> Projects.visible()
    |> Enum.sort()
  end
end
