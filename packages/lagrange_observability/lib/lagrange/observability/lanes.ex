defmodule Lagrange.Observability.Lanes do
  @moduledoc """
  An orchestrator machine's lanes as states (`monitoring-console/FR-001`):
  from a kept batch's gatehouse events of actor `orchestrator`, one
  `lane.run/<source>/<repo>/<lane>` per lane off the trunk, holding the
  gate running in it and since when, and one `gate.median/<source>/<gate>`
  per gate, the median seconds of its last 5 passed runs on the machine.
  A machine without a loop reports no state of its own, so these are what
  shows its lanes.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Observability.State

  @kinds ~w(gate_step gate_run task_landed)
  @trunk [nil, "", "main", "master", "HEAD"]
  @recent 5

  @doc "Puts the lane and gate-median states that `records` of `source` change."
  @spec put(struct(), [map()]) :: :ok
  def put(source, records) do
    events =
      for %{"kind" => "event", "envelope" => %{"actor" => "orchestrator", "kind" => kind} = e} <-
            records,
          kind in @kinds,
          at = at(e["at"]),
          do: Map.put(e, "at", at)

    events = Enum.sort_by(events, &DateTime.to_unix(&1["at"], :microsecond))

    events
    |> Enum.reject(&(&1["lane"] in @trunk))
    |> Enum.group_by(&{&1["repo"], &1["lane"]})
    |> Enum.each(fn {{repo, lane}, mine} -> lane(source, repo, lane, mine) end)

    events
    |> Enum.filter(&passed?/1)
    |> Enum.group_by(& &1["data"]["gate"], & &1["data"]["seconds"])
    |> Enum.each(fn {gate, seconds} -> median(source, gate, seconds) end)
  end

  defp lane(source, repo, lane, events) do
    key = "#{source.name}/#{repo}/#{lane}"
    prior = stored("lane.run", key) || %{}
    value = Enum.reduce(events, prior, &step/2)
    put_state(source, "lane.run", key, value, List.last(events)["at"])
  end

  defp step(%{"kind" => "gate_step", "data" => data} = e, value) do
    gate = data["gate"]

    if value["status"] == "running" and value["gate"] == gate and value["sha"] == e["sha"],
      do: value,
      else:
        base(value, e)
        |> Map.merge(%{
          "gate" => gate,
          "sha" => e["sha"],
          "since" =>
            iso(DateTime.add(e["at"], -round((data["seconds"] || 0) * 1000), :millisecond))
        })
  end

  defp step(%{"kind" => "gate_run", "data" => data} = e, value),
    do:
      base(value, e)
      |> Map.merge(%{
        "gate" => nil,
        "sha" => e["sha"],
        "since" => iso(e["at"]),
        "last" => "#{data["gate"]} #{data["status"]}"
      })

  defp step(%{"kind" => "task_landed"} = e, value),
    do: base(value, e) |> Map.merge(%{"status" => "closed", "gate" => nil})

  defp base(value, e),
    do:
      Map.merge(value, %{
        "status" => "running",
        "repo" => e["repo"],
        "lane" => e["lane"],
        "change" => e["change"] || value["change"]
      })

  defp passed?(%{"kind" => "gate_run", "data" => %{"status" => "passed", "seconds" => s} = d}),
    do: is_number(s) and is_binary(d["gate"])

  defp passed?(_event), do: false

  defp median(source, gate, seconds) do
    key = "#{source.name}/#{gate}"
    prior = (stored("gate.median", key) || %{})["recent"] || []
    recent = Enum.take(prior ++ seconds, -@recent)
    sorted = Enum.sort(recent)
    n = length(sorted)

    middle =
      if rem(n, 2) == 1,
        do: Enum.at(sorted, div(n, 2)),
        else: (Enum.at(sorted, div(n, 2) - 1) + Enum.at(sorted, div(n, 2))) / 2

    put_state(source, "gate.median", key, %{"seconds" => middle, "recent" => recent}, nil)
  end

  @doc false
  def stored(kind, key) do
    State
    |> Ash.Query.filter(subject_kind == ^kind and subject_key == ^key)
    |> read()
    |> case do
      [] -> nil
      [state | _] -> state.value
    end
  end

  @doc false
  def states(kind, source_id),
    do: State |> Ash.Query.filter(subject_kind == ^kind and source_id == ^source_id) |> read()

  defp read(query), do: Ash.read!(query, authorize?: false)

  @doc false
  def put_state(source, kind, key, value, at) do
    State
    |> Ash.Changeset.for_create(
      :put,
      %{subject_kind: kind, subject_key: key, value: value, source_id: source.id, at: at},
      authorize?: false
    )
    |> Ash.create!()

    :ok
  end

  defp at(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp at(_other), do: nil

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
