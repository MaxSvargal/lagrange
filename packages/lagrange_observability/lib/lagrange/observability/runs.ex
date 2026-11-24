defmodule Lagrange.Observability.Runs do
  @moduledoc """
  A machine's runs as states, from its forwarded gatehouse events: one
  `agent.run/<source>/<id>` per subagent from its `agent_run` start and
  stop events (`observability/FR-040`), and one
  `deploy.run/<source>/<target>` per deploy target from its `deploy_run`
  start and end events, closed with the end's outcome
  (`observability/FR-041`). A run is `running` from its start and closed
  at its end or a day after its start. A loop's own subagents are left
  out: its state reporter sends them.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Observability.State

  @stale_s 86_400
  # event kind => {state kind, the data key naming the run}
  @runs %{"agent_run" => {"agent.run", "agent"}, "deploy_run" => {"deploy.run", "target"}}

  @doc "Puts the run states that `records` of `source` change, then closes its runs a day old."
  @spec put(struct(), [map()]) :: :ok
  def put(source, records) do
    records
    |> events()
    |> Enum.each(&step(source, &1))

    for {_event, {kind, _id}} <- @runs, do: close_stale(source, kind)
    :ok
  end

  defp events(records) do
    for %{"kind" => "event", "envelope" => %{"kind" => kind} = e} <- records,
        Map.has_key?(@runs, kind),
        not (kind == "agent_run" and e["actor"] == "loop"),
        is_map(e["data"]),
        safe?(e["data"][elem(@runs[kind], 1)]),
        at = at(e["at"]) do
      Map.put(e, "at", at)
    end
    |> Enum.sort_by(&DateTime.to_unix(&1["at"], :microsecond))
  end

  defp step(source, %{"kind" => kind, "data" => %{"phase" => "start"} = data} = e) do
    {state, id} = @runs[kind]

    put(
      source,
      state,
      "#{source.name}/#{data[id]}",
      Map.merge(started(kind, data), %{
        "status" => "running",
        "repo" => e["repo"],
        "since" => iso(e["at"])
      }),
      e["at"]
    )
  end

  defp step(source, %{"kind" => kind, "data" => %{"phase" => phase} = data} = e)
       when phase in ["stop", "end"] do
    {state, id} = @runs[kind]
    key = "#{source.name}/#{data[id]}"
    prior = stored(state, key) || %{"since" => nil}
    status = if kind == "deploy_run", do: outcome(data["outcome"]), else: "closed"

    put(
      source,
      state,
      key,
      Map.merge(prior, %{"status" => status, "until" => iso(e["at"])}),
      e["at"]
    )
  end

  defp step(_source, _event), do: :ok

  defp started("agent_run", data),
    do: %{"kind" => data["agent_type"], "session" => data["session"]}

  defp started("deploy_run", data), do: %{"target" => data["target"], "sha" => data["sha"]}

  defp outcome(outcome) when outcome in ["ok", "failed"], do: outcome
  defp outcome(_other), do: "failed"

  defp close_stale(source, kind) do
    now = DateTime.utc_now()

    for state <-
          State
          |> Ash.Query.filter(subject_kind == ^kind and source_id == ^source.id)
          |> Ash.read!(authorize?: false),
        state.value["status"] == "running",
        since = at(state.value["since"]),
        DateTime.diff(now, since) >= @stale_s do
      put(source, kind, state.subject_key, Map.put(state.value, "status", "closed"), now)
    end

    :ok
  end

  defp stored(kind, key) do
    State
    |> Ash.Query.filter(subject_kind == ^kind and subject_key == ^key)
    |> Ash.read_one!(authorize?: false)
    |> then(&(&1 && &1.value))
  end

  defp put(source, kind, key, value, at) do
    State
    |> Ash.Changeset.for_create(
      :put,
      %{subject_kind: kind, subject_key: key, value: value, source_id: source.id, at: at},
      authorize?: false
    )
    |> Ash.create!()

    :ok
  end

  defp safe?(id), do: is_binary(id) and id != "" and not String.contains?(id, "/")

  defp at(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp at(_other), do: nil

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
