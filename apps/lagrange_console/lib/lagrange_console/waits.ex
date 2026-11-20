defmodule LagrangeConsole.Waits do
  @moduledoc """
  What waits on an answer (`monitoring-console/FR-002`): the open holds,
  asks and items, each with who can answer it (its `addressee`), its age,
  whether it is overdue and the command that answers or lifts it; the
  counts and waits per addressee; the list oldest first in pages of 25.
  """
  @kinds ~w(loop.hold loop.ask loop.item)
  @page 25
  @overdue_hours 24

  @doc "The subject kinds of waits."
  @spec kinds() :: [String.t()]
  def kinds, do: @kinds

  @doc "The page size of the list."
  @spec page_size() :: pos_integer()
  def page_size, do: @page

  @doc "Hours after which an item is overdue (`config :lagrange_console, overdue_hours:`)."
  @spec overdue_hours() :: pos_integer()
  def overdue_hours, do: Application.get_env(:lagrange_console, :overdue_hours, @overdue_hours)

  @doc "The open waits of `states` in `scope`, oldest first, at `now`."
  @spec open([struct()], String.t() | nil, DateTime.t()) :: [map()]
  def open(states, scope, now) do
    limit = overdue_hours() * 3600

    for %{subject_kind: kind, value: %{"status" => "open"} = v} = s <- states,
        kind in @kinds,
        scope == nil or v["repo"] == scope do
      since = parse(v["since"]) || s.changed_at
      age = max(DateTime.diff(now, since), 0)

      %{
        id: s.subject_key,
        kind: kind |> String.replace_prefix("loop.", ""),
        item_kind: v["kind"],
        who: who(kind, v),
        repo: v["repo"],
        change: change(v),
        by: v["by"],
        reason: v["kind"] || v["lifts"] || v["task"],
        since: since,
        age: age,
        overdue?: age > limit,
        command: command(kind, s.subject_key, v)
      }
    end
    |> Enum.sort_by(&{-&1.age, &1.id})
  end

  defp who("loop.ask", v), do: v["addressee"] || "orchestrator"
  defp who(_kind, v), do: if(v["addressee"] == "person", do: "person", else: "orchestrator")

  defp change(%{"change" => change}) when is_binary(change), do: change
  defp change(%{"target" => "change:" <> change}), do: change
  defp change(_v), do: nil

  defp command("loop.hold", _id, %{"target" => "change:" <> change}),
    do: "mix lagrange.loop resume --change #{change}"

  defp command("loop.hold", _id, %{"target" => "stream:" <> stream}),
    do: "mix lagrange.loop resume --stream #{stream}"

  defp command("loop.hold", _id, _v), do: "mix lagrange.loop resume"
  defp command("loop.ask", id, _v), do: "mix lagrange.loop answer #{id} TEXT"
  defp command("loop.item", id, _v), do: "mix lagrange.loop decide #{id} ANSWER"

  @doc "The waits `who` (`\"all\"`, `\"person\"`, `\"orchestrator\"`) of `kind` (`\"all\"` or a kind)."
  @spec filter([map()], String.t(), String.t()) :: [map()]
  def filter(waits, who, kind) do
    Enum.filter(waits, &(who in ["all", &1.who] and kind in ["all", &1.kind]))
  end

  @doc "Page `n` (from 1) of `waits` and the number of pages."
  @spec page([map()], pos_integer()) :: {[map()], pos_integer()}
  def page(waits, n) do
    pages = max(ceil(length(waits) / @page), 1)
    n = n |> max(1) |> min(pages)
    {Enum.slice(waits, (n - 1) * @page, @page), pages}
  end

  @doc """
  The counts per addressee, the median wait per addressee, the oldest, the
  overdue count, and per kind and addressee the ages, person first, then by
  oldest.
  """
  @spec summary([map()]) :: map()
  def summary(waits) do
    by_who = Enum.group_by(waits, & &1.who)

    %{
      open: length(waits),
      person: length(Map.get(by_who, "person", [])),
      orchestrator: length(Map.get(by_who, "orchestrator", [])),
      groups: groups(waits),
      median: Map.new(by_who, fn {who, list} -> {who, median(Enum.map(list, & &1.age))} end),
      oldest: waits |> Enum.map(& &1.age) |> Enum.max(fn -> nil end),
      overdue: Enum.count(waits, & &1.overdue?)
    }
  end

  defp groups(waits) do
    waits
    |> Enum.group_by(&{&1.item_kind || &1.kind, &1.who}, & &1.age)
    |> Enum.map(fn {{kind, who}, ages} -> %{kind: kind, who: who, ages: ages} end)
    |> Enum.sort_by(&{&1.who != "person", -Enum.max(&1.ages), &1.kind})
  end

  @doc "The middle of `values`, the lower one of an even count."
  @spec median([number()]) :: number() | nil
  def median([]), do: nil

  def median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted) - 1, 2))
  end

  @doc "The `share` quantile of `values`, by nearest rank."
  @spec quantile([number()], float()) :: number() | nil
  def quantile([], _share), do: nil

  def quantile(values, share) do
    sorted = Enum.sort(values)
    Enum.at(sorted, max(ceil(share * length(sorted)) - 1, 0))
  end

  @doc """
  From the wait subjects' changes since `from`: the items opened per day and
  kind, and per day and addressee the median and 90th percentile seconds
  closed items waited.
  """
  @spec history([struct()], String.t() | nil) :: %{opened: [map()], answered: [map()]}
  def history(changes, scope) do
    events =
      Enum.filter(changes, fn c ->
        c.subject_kind in @kinds and
          (scope == nil or (c.to["repo"] || (c.from || %{})["repo"]) == scope)
      end)

    opened =
      for(
        c <- events,
        c.to["status"] == "open",
        is_nil(c.from) or c.from["status"] != "open",
        do: c
      )
      |> Enum.frequencies_by(&{Date.to_iso8601(DateTime.to_date(&1.changed_at)), &1.subject_kind})
      |> Enum.map(fn {{day, kind}, n} ->
        %{day: day, kind: String.replace_prefix(kind, "loop.", ""), count: n}
      end)
      |> Enum.sort_by(&{&1.day, &1.kind})

    answered =
      for(
        %{to: %{"status" => "closed"}, from: %{"status" => "open"} = from} = c <- events,
        since = parse(from["since"]),
        since != nil,
        do:
          {Date.to_iso8601(DateTime.to_date(c.changed_at)), who(c.subject_kind, from),
           DateTime.diff(c.changed_at, since)}
      )
      |> Enum.group_by(&{elem(&1, 0), elem(&1, 1)}, &elem(&1, 2))
      |> Enum.map(fn {{day, who}, seconds} ->
        %{day: day, who: who, p50: median(seconds), p90: quantile(seconds, 0.9)}
      end)
      |> Enum.sort_by(&{&1.day, &1.who})

    %{opened: opened, answered: answered}
  end

  @doc "`seconds` as minutes, hours or days."
  @spec age(number() | nil) :: String.t()
  def age(nil), do: "-"
  def age(seconds) when seconds < 3600, do: "#{div(round(seconds), 60)} min"
  def age(seconds) when seconds < 86_400, do: "#{round(seconds / 3600)} h"
  def age(seconds), do: "#{Float.round(seconds / 86_400, 1)} d"

  defp parse(nil), do: nil

  defp parse(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end
end
