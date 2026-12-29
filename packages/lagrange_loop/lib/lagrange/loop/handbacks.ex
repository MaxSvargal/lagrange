defmodule Lagrange.Loop.Handbacks do
  @moduledoc """
  The unlanded hand-back branches (`coding-loop/FR-10012`, `Gatehouse.OpenSpec.Carried`):
  their status lines and JSON, each aged from its head's committer time, and
  the watch's one `handback:CHANGE` alert item per change with a hand-back older
  than 30 minutes, naming its branches newest first, closed once each is landed
  or gone. On a host with lane reports only a branch whose report hands it back
  alerts (`Lagrange.Loop.LaneReports`): one kept as the base of a later lane does not.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Carried
  alias Lagrange.Loop.{Inbox, LaneReports}

  @alert_after 30 * 60

  @doc "One `handback BRANCH: SHORT, AGE old, CHANGES` line per hand-back, `now` in unix seconds."
  @spec lines(Path.t(), integer()) :: [String.t()]
  def lines(root, now \\ System.os_time(:second)) do
    for h <- Carried.handbacks(root) do
      changes = if h.changes == [], do: "no change named", else: Enum.join(h.changes, ", ")

      "handback #{h.branch}: #{short(h.head)}, #{age(now - h.committed)} old, #{changes}" <>
        if(h.known, do: "", else: ", not known yet whether main holds it")
    end
  end

  @doc "The hand-backs as data for `status --json`."
  @spec json(Path.t(), integer()) :: [map()]
  def json(root, now \\ System.os_time(:second)) do
    for h <- Carried.handbacks(root) do
      %{
        "branch" => h.branch,
        "head" => h.head,
        "age_s" => now - h.committed,
        "changes" => h.changes,
        "known" => h.known
      }
    end
  end

  @doc "Keeps the `handback:` alert items of the hand-backs older than 30 minutes, `reports` the lane reports directory. A branch git has not answered about opens none and closes none."
  @spec tick(Path.t(), keyword() | nil, Path.t() | nil, integer()) :: :ok
  def tick(root, config, reports, now \\ System.os_time(:second)) do
    named = named(root)

    wanted =
      for {subject, [newest | older]} <-
            root
            |> Carried.handbacks()
            |> Enum.filter(&(&1.known or &1.branch in named))
            |> Enum.filter(&(now - &1.committed > @alert_after))
            |> Enum.filter(&(is_nil(reports) or LaneReports.handed_back?(reports, &1.branch)))
            |> Enum.reverse()
            |> Enum.group_by(&(List.first(&1.changes) || &1.branch)) do
        %{
          kind: "alert",
          addressee: "orchestrator",
          change: List.first(newest.changes),
          key: "handback:" <> subject,
          reason:
            "#{newest.branch} at #{short(newest.head)} is handed back and not on main; " <>
              "land it with mix lagrange.ship #{newest.branch}" <> older(older),
          data: %{
            "branch" => newest.branch,
            "head" => newest.head,
            "changes" => newest.changes,
            "older" => Enum.map(older, & &1.branch)
          }
        }
      end

    root |> Inbox.sync("handback:", wanted) |> Enum.each(&Inbox.announce(root, config, &1))
  end

  # The branches the open items name.
  defp named(root) do
    for %{key: "handback:" <> _, data: %{"branch" => branch} = data} <- Inbox.rows(root),
        name <- [branch | data["older"] || []],
        do: name
  end

  defp older([]), do: ""

  defp older(branches),
    do:
      "; older and not on main: " <>
        Enum.map_join(branches, ", ", &"#{&1.branch} at #{short(&1.head)}")

  defp age(seconds) when seconds < 7200, do: "#{max(div(seconds, 60), 0)} min"
  defp age(seconds), do: "#{div(seconds, 3600)} h"

  defp short(sha), do: String.slice(sha, 0, 12)
end
