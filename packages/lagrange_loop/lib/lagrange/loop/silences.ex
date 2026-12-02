defmodule Lagrange.Loop.Silences do
  @moduledoc """
  The watch's items for the silences of a loop host: a change that waits
  long for a slot keeps one `slot_wait` item (`coding-loop/FR-590`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  @ends ["slot_taken", "slot_timeout", "loop_ended"]

  @doc """
  Keeps one `slot_wait` item per change whose live loop waits for a slot
  and whose slot waits since its last task commit add up past
  `health: [slot_wait_minutes:]`, and closes the others. `tick` holds
  `:live` (`%{loop, changes, holds}`) and `:now`. The open items' keys.
  """
  @spec slot_wait(Path.t(), map(), keyword()) :: [String.t()]
  def slot_wait(root, tick, config) do
    minutes = config[:health][:slot_wait_minutes]
    waiting = if minutes, do: Enum.reject(tick.live, &Map.get(&1, :holds, true)), else: []
    live = MapSet.new(tick.live, & &1.loop.id)

    keys =
      for l <- waiting,
          change <- l.changes,
          {ms, last} = waited(root, change, tick.now),
          last != nil and ms >= minutes * 60_000,
          uniq: true,
          do: open_slot_wait(root, config, {change, l.loop, last, ms}, live)

    Inbox.close(root, "slot_wait:", keys)
    keys
  end

  # The milliseconds `change` waited for slots since its last converged task,
  # a wait still open counting up to `now`, and its newest `slot_waiting`.
  defp waited(root, change, now) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in ["slot_waiting", "slot_taken", "slot_timeout"] or
          (kind == "verdict" and change == ^change)
      )
      |> Ash.read!()

    since =
      for(
        e <- events,
        e.kind == "verdict",
        e.data["verdict"] == "converged",
        do: e.inserted_at
      )
      |> Enum.max(DateTime, fn -> nil end)

    waits =
      events
      |> Enum.filter(
        &(&1.kind == "slot_waiting" and change in (&1.data["changes"] || []) and
            after?(&1.inserted_at, since))
      )
      |> Enum.sort_by(& &1.inserted_at, DateTime)

    ends = ends(root, events, waits)
    total = Enum.reduce(waits, 0, &(&2 + span(&1, ends, now)))
    {total, List.last(waits)}
  end

  defp ends(_root, _events, []), do: []

  defp ends(root, events, waits) do
    ids = Enum.map(waits, & &1.loop_id)

    ended =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "loop_ended" and loop_id in ^ids)
      |> Ash.read!()

    (Enum.filter(events, &(&1.kind in @ends and &1.loop_id in ids)) ++ ended)
    |> Enum.sort_by(& &1.inserted_at, DateTime)
  end

  # One wait: the `waited_ms` its `slot_taken` gives, else up to the loop's
  # next end, else up to `now`.
  defp span(wait, ends, now) do
    case Enum.find(
           ends,
           &(&1.loop_id == wait.loop_id and after?(&1.inserted_at, wait.inserted_at))
         ) do
      %{kind: "slot_taken", data: %{"waited_ms" => ms}} when is_integer(ms) -> ms
      %{inserted_at: at} -> max(DateTime.diff(at, wait.inserted_at, :millisecond), 0)
      nil -> max(DateTime.diff(now, wait.inserted_at, :millisecond), 0)
    end
  end

  defp after?(_at, nil), do: true
  defp after?(at, since), do: DateTime.compare(at, since) == :gt

  defp open_slot_wait(root, config, {change, loop, wait, ms}, live) do
    key = "slot_wait:" <> change

    holders =
      for h <- wait.data["holders"] || [],
          do: %{"loop" => h["loop"], "live" => MapSet.member?(live, h["loop"])}

    named =
      Enum.map_join(holders, "; ", fn h ->
        "loop #{String.slice(h["loop"], 0, 8)} (#{if h["live"], do: "live", else: "not live"})"
      end)

    reason =
      "#{change} has waited #{div(ms, 60_000)} minutes for a slot of #{wait.data["pool"]} " <>
        "(#{wait.data["size"]} slots) in loop #{String.slice(loop.id, 0, 8)}; held by " <>
        if(named == "", do: "nobody", else: named)

    data = %{
      "change" => change,
      "loop" => loop.id,
      "size" => wait.data["size"],
      "pool" => wait.data["pool"],
      "holders" => holders,
      "waited_ms" => ms
    }

    Inbox.alert(root, config, %{
      kind: "slot_wait",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "mix lagrange.loop status",
      key: key,
      data: data
    })

    key
  end
end
