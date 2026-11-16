defmodule Lagrange.Loop.Health do
  @moduledoc """
  The watch's health items: a tick idle with work keeps one `stall` item
  for the orchestrator and says so once (`coding-loop/FR-272`), and a base
  red too long keeps one `red_base` item (`coding-loop/FR-274`), and a
  base over a dependency-chain ceiling keeps one `chains` item
  (`coding-loop/FR-493`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Status}
  alias Lagrange.Loop.Store.Event

  @doc """
  Opens or closes the `stall` item of `root` after a tick: `tick` holds
  the tick's `:start`, `:plan`, `:waiting` and `:live`, `:now`, and `:red`,
  the red base as `red/3` gives it.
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
            Enum.join(waits, "\n") <> if(tick[:red], do: "\n" <> tick.red, else: ""),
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

  @doc """
  Records the base of `root` turning red or green, keeps the `red_base`
  item while it has been red `red_minutes` or longer at `tick.now`, and
  returns the red base as one line, or `nil`. `tick` holds `:now` and
  `:commit`, the base head.
  """
  @spec red(Path.t(), map(), keyword()) :: String.t() | nil
  def red(root, tick, config) do
    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["base_red", "base_green"])
      |> Ash.read!()
      |> List.last()

    case {Status.red_main(root), last} do
      {nil, %{kind: "base_red"}} ->
        record(root, "base_green", %{})
        Inbox.close(root, "red:")
        nil

      {nil, _} ->
        nil

      {_marker, %{kind: "base_red"} = red} ->
        open_red(root, red, tick, config)

      {marker, _} ->
        [sha | why] = String.split(marker, " ", parts: 2)
        red = record(root, "base_red", %{"sha" => sha, "why" => Enum.join(why)})
        open_red(root, red, tick, config)
    end
  end

  defp open_red(root, red, tick, config) do
    at = red.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    %{"sha" => sha, "why" => why} = red.data

    behind =
      case Git.run(root, ["rev-list", "--count", "refs/remotes/origin/green.." <> tick.commit]) do
        {:ok, n} -> "; green is #{String.trim(n)} commits behind the base"
        _ -> ""
      end

    line = "the base is red at #{sha} since #{at}: #{why}#{behind}"
    minutes = config[:health][:red_minutes]

    if minutes && DateTime.diff(tick.now, red.inserted_at) >= minutes * 60 do
      Inbox.alert(root, config, %{
        kind: "red_base",
        addressee: "orchestrator",
        reason: line,
        key: "red:" <> sha,
        data: %{"sha" => sha, "since" => at, "why" => why}
      })
    end

    line
  end

  @doc """
  Keeps one `chains` item for the orchestrator while the waiting share or
  the longest chain of the base checkout `view` is above its ceiling,
  naming each such figure and the chain's first change, and closes it at
  the first tick with both at or under (`coding-loop/FR-493`). The reason,
  or `nil`.
  """
  @spec chains(Path.t(), Path.t(), keyword() | nil, keyword()) :: String.t() | nil
  def chains(root, view, settings, config) do
    figures = Status.chains(view, settings)

    case Status.over_ceilings(figures) do
      [] ->
        Inbox.close(root, "chains:")
        nil

      over ->
        %{"from" => from, "to" => to} = figures["longest_chain"]

        reason =
          Enum.join(over, " and ") <>
            "; the longest chain runs from #{from} to #{to}; land or cut its edges first"

        Inbox.alert(root, config, %{
          kind: "chains",
          addressee: "orchestrator",
          reason: reason,
          evidence: "mix gatehouse.openspec.roadmap --chains",
          key: "chains:ceiling",
          data: figures
        })

        Inbox.revise(root, "chains:ceiling", reason)
        reason
    end
  end

  defp record(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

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
