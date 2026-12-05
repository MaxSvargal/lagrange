defmodule Lagrange.Loop.Steward.Wakes do
  @moduledoc """
  The orchestrator's wakes and their cost (`coding-loop/FR-369`, design D11).
  A wake is a `turn` event of a session the policy names under `wakes:
  orchestrator` whose `started_by` is `host` (an alert, an inbox item, a
  waiter's exit); a turn a person's message started is not one. Its tokens
  are the turn's `weighted` figure of `Lagrange.Loop.Spend`, else the sum of
  its input, cache and output tokens.

  `days/3` gives per UTC day the wakes and the median and largest tokens per
  wake; `weeks/3` gives per ISO week the wakes per day and the median tokens
  per wake with the change in percent from the week before, and opens one
  inbox item for the last week when a figure did not fall and is still above
  the policy's floor for it (`wakes_per_day_floor`, `tokens_per_wake_floor`;
  no floor means none is reached).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.Policy
  alias Lagrange.Loop.Store.Event

  @doc "The wakes of `root` as `%{at:, tokens:}`, oldest first, for the sessions `sessions`."
  @spec wakes(Path.t(), [String.t()]) :: [%{at: DateTime.t(), tokens: non_neg_integer()}]
  def wakes(_root, []), do: []

  def wakes(root, sessions) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "turn" and data[:session] in ^sessions and data[:started_by] == "host"
    )
    |> Ash.read!()
    |> Enum.map(&%{at: &1.inserted_at, tokens: tokens(&1.data)})
    |> Enum.sort_by(& &1.at, DateTime)
  end

  defp tokens(%{"weighted" => n}) when is_number(n), do: round(n)

  defp tokens(data),
    do:
      Enum.sum(
        for k <- ~w(input cache_creation cache_read output), is_number(data[k]), do: data[k]
      )

  @doc "The orchestrator sessions and floors of the policy of `opts`; none when it does not read."
  @spec settings(keyword()) :: map()
  def settings(opts) do
    case Policy.read(Policy.path(opts)) do
      {:ok, %{wakes: wakes}} -> wakes
      _ -> %{orchestrator: [], wakes_per_day_floor: nil, tokens_per_wake_floor: nil}
    end
  end

  @doc "The wake figures of each day of `dates` and a total, for `wakes`."
  @spec days([Date.t()], [map()]) :: [map()]
  def days(dates, wakes) do
    rows =
      for d <- dates do
        figures(Enum.filter(wakes, &(DateTime.to_date(&1.at) == d)))
      end

    rows ++ [figures(Enum.filter(wakes, &(DateTime.to_date(&1.at) in dates)))]
  end

  defp figures(wakes) do
    sorted = wakes |> Enum.map(& &1.tokens) |> Enum.sort()

    %{
      "wakes" => length(wakes),
      "tokens_per_wake_median" => median(sorted),
      "tokens_per_wake_max" => List.last(sorted)
    }
  end

  @doc """
  The `n` ISO weeks up to the week of `now`, oldest first, and the item of
  the last one (`opts[:policy]` names the policy).
  """
  @spec weeks(Path.t(), pos_integer(), DateTime.t(), keyword()) :: [map()]
  def weeks(root, n, now, opts \\ []) do
    s = settings(opts)
    wakes = wakes(root, s.orchestrator)
    today = DateTime.to_date(now)
    monday = Date.add(today, 1 - Date.day_of_week(today))
    mondays = for i <- (n - 1)..0//-1, do: Date.add(monday, -7 * i)

    weeks =
      mondays
      |> Enum.map(fn m ->
        days = Enum.min([7, Date.diff(today, m) + 1])
        these = Enum.filter(wakes, &(Date.diff(DateTime.to_date(&1.at), m) in 0..6))
        sorted = these |> Enum.map(& &1.tokens) |> Enum.sort()
        {y, w} = :calendar.iso_week_number(Date.to_erl(m))

        %{
          "week" => "#{y}-W#{String.pad_leading(to_string(w), 2, "0")}",
          "wakes_per_day" => Float.round(length(these) / days, 2),
          "tokens_per_wake" => median(sorted)
        }
      end)
      |> changes()
      |> Enum.map(&Map.merge(&1, Lagrange.Loop.PlanItems.week(root, &1["week"])))

    item(root, List.last(weeks), s)
    weeks
  end

  defp changes(weeks) do
    {out, _} =
      Enum.map_reduce(weeks, nil, fn w, before ->
        {Map.merge(w, %{
           "wakes_change" => change(before && before["wakes_per_day"], w["wakes_per_day"]),
           "tokens_change" => change(before && before["tokens_per_wake"], w["tokens_per_wake"])
         }), w}
      end)

    out
  end

  defp change(nil, _), do: nil
  defp change(_, nil), do: nil
  defp change(before, _) when before == 0, do: nil
  defp change(before, now), do: Float.round((now - before) / before * 100, 1)

  # One item for the week, named for each figure that did not fall and is
  # still above its floor.
  defp item(_root, nil, _s), do: :ok

  defp item(root, week, s) do
    named =
      for {label, change, value, floor} <- [
            {"wakes per day", week["wakes_change"], week["wakes_per_day"], s.wakes_per_day_floor},
            {"tokens per wake", week["tokens_change"], week["tokens_per_wake"],
             s.tokens_per_wake_floor}
          ],
          is_number(change) and change >= 0,
          is_nil(floor) or value > floor,
          do: "#{label} #{value} (#{sign(change)}#{change} percent against the week before)"

    key = "wakes:" <> week["week"]

    cond do
      named == [] ->
        :ok

      Enum.any?(Inbox.items(root), &(&1.key == key)) ->
        :ok

      true ->
        Inbox.open(root, %{
          kind: "wakes",
          addressee: "orchestrator",
          key: key,
          reason: "#{week["week"]} did not fall: " <> Enum.join(named, "; "),
          evidence: "mix lagrange.loop metrics --weeks 2",
          data: week
        })

        :ok
    end
  end

  defp sign(change) when change > 0, do: "+"
  defp sign(_), do: ""

  defp median([]), do: nil

  defp median(sorted) do
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid),
      else: div(Enum.at(sorted, mid - 1) + Enum.at(sorted, mid), 2)
  end
end
