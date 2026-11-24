defmodule Lagrange.Observability.Runs do
  @moduledoc """
  A machine's runs as states, from its forwarded gatehouse events
  (`observability/FR-040`): one `agent.run/<source>/<id>` per subagent
  from its `agent_run` start and stop events, `running` from the start and
  closed at the stop or a day after the start. A loop's own subagents are
  left out: its state reporter sends them.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Observability.State

  @stale_s 86_400

  @doc "Puts the run states that `records` of `source` change, then closes its runs a day old."
  @spec put(struct(), [map()]) :: :ok
  def put(source, records) do
    records
    |> events()
    |> Enum.each(&step(source, &1))

    close_stale(source, "agent.run")
  end

  defp events(records) do
    for %{"kind" => "event", "envelope" => %{"kind" => "agent_run"} = e} <- records,
        e["actor"] != "loop",
        is_map(e["data"]),
        safe?(e["data"]["agent"]),
        at = at(e["at"]) do
      Map.put(e, "at", at)
    end
    |> Enum.sort_by(&DateTime.to_unix(&1["at"], :microsecond))
  end

  defp step(source, %{"data" => %{"phase" => "start"} = data} = e) do
    put(
      source,
      "agent.run",
      "#{source.name}/#{data["agent"]}",
      %{
        "status" => "running",
        "repo" => e["repo"],
        "kind" => data["agent_type"],
        "session" => data["session"],
        "since" => iso(e["at"])
      },
      e["at"]
    )
  end

  defp step(source, %{"data" => %{"phase" => "stop"} = data} = e) do
    key = "#{source.name}/#{data["agent"]}"
    prior = stored("agent.run", key) || %{"since" => nil}

    put(
      source,
      "agent.run",
      key,
      Map.merge(prior, %{"status" => "closed", "until" => iso(e["at"])}),
      e["at"]
    )
  end

  defp step(_source, _event), do: :ok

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
