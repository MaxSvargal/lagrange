defmodule Gatehouse.OpenSpec.Debt.Report do
  @moduledoc """
  The debt ledger's totals (`testing/FR-1441`): entries and cost per metric
  by origin, the count against `budget`, the expired entries, and the count
  now, 7 and 28 days ago from the `debt_total` events, of which `record/3`
  appends at most one per UTC day. A manual duplicate is not counted.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Debt

  @kind "debt_total"
  @max_ids 200

  @type t :: %{
          today: Date.t(),
          entries: [Debt.entry()],
          count: non_neg_integer(),
          budget: non_neg_integer() | nil,
          cost: %{String.t() => non_neg_integer()},
          origins: %{String.t() => %{count: non_neg_integer(), cost: map()}},
          expired: [Debt.entry()],
          trend: %{now: non_neg_integer(), d7: integer() | nil, d28: integer() | nil}
        }

  @doc "The report of the ledger of `root` on `today`."
  @spec build(Path.t(), Date.t(), keyword()) :: t()
  def build(root, today, opts \\ []) do
    settings = Debt.settings(root)
    entries = Enum.filter(Debt.entries(root, opts), &is_nil(&1.duplicate_of))
    totals = totals(root)
    count = length(entries)

    %{
      today: today,
      entries: entries,
      count: count,
      budget: settings[:budget],
      cost: cost(entries),
      origins:
        entries
        |> Enum.group_by(& &1.origin)
        |> Map.new(fn {origin, group} -> {origin, %{count: length(group), cost: cost(group)}} end),
      expired: expired(entries, totals, today, settings[:default_days]),
      trend: %{
        now: count,
        d7: count_on(totals, Date.add(today, -7)),
        d28: count_on(totals, Date.add(today, -28))
      }
    }
  end

  @doc "Appends the report's `debt_total` event unless one is already there for its day."
  @spec record(Path.t(), t()) :: :ok | {:error, String.t()}
  def record(root, report) do
    day = Date.to_iso8601(report.today)

    if Enum.any?(totals(root), &String.starts_with?(&1["at"] || "", day)) do
      :ok
    else
      ids = Enum.map(report.entries, & &1.id)

      Gatehouse.Events.append(
        root,
        @kind,
        %{
          "count" => report.count,
          "cost" => report.cost,
          "ids" => Enum.take(ids, @max_ids),
          "ids_dropped" => max(length(ids) - @max_ids, 0)
        },
        source: "gatehouse.debt"
      )
    end
  end

  @doc "The report as lines of text."
  @spec text(t()) :: String.t()
  def text(report) do
    origins =
      for {origin, %{count: count, cost: cost}} <- Enum.sort(report.origins),
          do: "  #{origin}: #{count} entries, #{costs(cost)}\n"

    expired = for entry <- report.expired, do: "  " <> line(entry) <> "\n"
    t = report.trend

    IO.iodata_to_binary([
      "Debt ledger: #{report.count} entries (testing/FR-1439)\n",
      origins,
      "cost: #{costs(report.cost)}\n",
      budget(report),
      "trend: now #{t.now}, 7 days ago #{t.d7 || "-"}, 28 days ago #{t.d28 || "-"}\n",
      "expired: #{length(report.expired)}\n",
      expired
    ])
  end

  @doc "The report as a JSON-encodable map."
  @spec json(t()) :: map()
  def json(report) do
    %{
      "count" => report.count,
      "budget" => report.budget,
      "cost" => report.cost,
      "origins" =>
        Map.new(report.origins, fn {o, v} -> {o, %{"count" => v.count, "cost" => v.cost}} end),
      "trend" => %{"now" => report.trend.now, "d7" => report.trend.d7, "d28" => report.trend.d28},
      "entries" => Enum.map(report.entries, &entry_json/1),
      "expired" => Enum.map(report.expired, & &1.id)
    }
  end

  @doc "An entry as one line: where, origin, metric and cost, end, closing and what."
  @spec line(Debt.entry()) :: String.t()
  def line(e) do
    ended = if e.expiry, do: ", ends #{e.expiry}", else: ""
    closing = if e.closing, do: ", closing #{e.closing}", else: ""
    "#{e.where} (#{e.origin}, #{e.metric} #{e.cost}#{ended}#{closing}): #{e.what}"
  end

  defp entry_json(entry) do
    entry
    |> Map.update!(:expiry, &(&1 && Date.to_iso8601(&1)))
    |> Map.new(fn {k, v} -> {Atom.to_string(k), v} end)
  end

  defp budget(%{budget: nil, count: count}), do: "budget: #{count}, none set\n"
  defp budget(%{budget: budget, count: count}), do: "budget: #{count} of #{budget}\n"

  defp costs(cost) when cost == %{}, do: "none"
  defp costs(cost), do: Enum.map_join(Enum.sort(cost), ", ", fn {m, c} -> "#{m} #{c}" end)

  defp cost(entries) do
    Enum.reduce(entries, %{}, fn e, acc -> Map.update(acc, e.metric, e.cost, &(&1 + e.cost)) end)
  end

  defp totals(root) do
    for %{"kind" => @kind} = event <- Gatehouse.Events.read(root, with_test: true, kind: @kind),
        do: event
  end

  defp count_on(totals, day) do
    iso = Date.to_iso8601(day)

    totals
    |> Enum.filter(&((&1["at"] || "") <= iso <> "T23:59:59Z"))
    |> List.last()
    |> case do
      %{"data" => %{"count" => count}} -> count
      _ -> nil
    end
  end

  defp expired(entries, totals, today, default_days) do
    first = first_sightings(totals)

    Enum.filter(entries, fn
      %{expiry: %Date{} = expiry} ->
        Date.before?(expiry, today)

      %{id: id} ->
        case first[id] do
          nil -> false
          seen -> Date.diff(today, seen) >= default_days
        end
    end)
  end

  defp first_sightings(totals) do
    for %{"at" => at, "data" => %{"ids" => ids}} <- totals,
        {:ok, at, _} <- [DateTime.from_iso8601(at)],
        id <- ids,
        reduce: %{} do
      acc -> Map.put_new(acc, id, DateTime.to_date(at))
    end
  end
end
