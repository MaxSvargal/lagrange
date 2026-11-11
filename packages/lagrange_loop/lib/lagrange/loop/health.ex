defmodule Lagrange.Loop.Health do
  @moduledoc """
  The watch's health items: a tick idle with work keeps one `stall` item
  for the orchestrator and says so once (`coding-loop/FR-272`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  @doc """
  Opens or closes the `stall` item of `root` after a tick: `tick` holds
  the tick's `:start`, `:plan`, `:waiting` and `:live`, and `:now`.
  """
  @spec stall(Path.t(), map(), keyword()) :: :stalled | :moving
  def stall(root, tick, config) do
    minutes = config[:health][:stall_minutes]
    since = minutes && idle?(tick) && since(root)

    if since && DateTime.diff(tick.now, since) >= minutes * 60 do
      at = since |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      key = "stall:" <> at
      waits = Enum.map(tick.waiting, fn {change, reason} -> "#{change}: #{reason}" end)

      attrs = %{
        kind: "stall",
        addressee: "orchestrator",
        reason:
          "the loop is idle with work since #{at}; #{length(waits)} changes wait:\n" <>
            Enum.join(waits, "\n"),
        key: key,
        data: %{"since" => at, "waiting" => waits}
      }

      if Inbox.alert(root, config, attrs) == :new,
        do:
          IO.puts(
            :stderr,
            "warning: the loop is idle with work since #{at}: #{length(waits)} changes wait"
          )

      Inbox.close(root, "stall:", [key])
      :stalled
    else
      Inbox.close(root, "stall:")
      :moving
    end
  end

  defp idle?(tick),
    do: tick.start == [] and tick.plan == [] and tick.live == [] and tick.waiting != []

  defp since(root) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["watch_started", "loop_ended"])
      |> Ash.read!()
      |> Enum.map(& &1.inserted_at)

    waits = for i <- Inbox.items(root), i.kind == "wait", do: i.inserted_at
    waits = if waits == [], do: [], else: [Enum.min(waits, DateTime)]

    case events ++ waits do
      [] -> nil
      times -> Enum.max(times, DateTime)
    end
  end
end
