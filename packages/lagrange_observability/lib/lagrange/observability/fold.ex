defmodule Lagrange.Observability.Fold do
  @moduledoc """
  Folds the metric points of kept batches into the minute rollups of their
  source and each touched minute into its hour (`observability/FR-018`): a
  gauge as min, max, sum and count, a monotonic sum as its increase with a
  decrease read as a reset, a histogram as its counts. A batch is marked
  folded in the transaction that folds it, so a second run skips it.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.HourRollup
  alias Lagrange.Observability.Rollup

  @page 500
  @source_minutes_days 14
  @hour_days 400

  @doc """
  Folds up to one page of unfolded batches; answers how many it folded and
  emits `[:lagrange, :observe, :fold]` with their count and the age in
  seconds of the oldest.
  """
  @spec run(keyword()) :: non_neg_integer()
  def run(opts \\ []) do
    {:ok, {folded, lag}} =
      Lagrange.Resource.repo().transaction(fn ->
        batches =
          Batch
          |> Ash.Query.filter(is_nil(folded_at))
          |> Ash.Query.sort(source_id: :asc, seq: :asc)
          |> Ash.Query.limit(Keyword.get(opts, :page, @page))
          |> Ash.Query.load(:source)
          |> Ash.read!(authorize?: false)

        batches
        |> Enum.group_by(& &1.source)
        |> Enum.each(fn {source, kept} ->
          records = Enum.flat_map(kept, &records/1)
          fold(source.name, records, previous(source.id, hd(kept).seq))
        end)

        mark(Enum.map(batches, & &1.id))
        {length(batches), lag(batches)}
      end)

    :telemetry.execute([:lagrange, :observe, :fold], %{batches: folded, lag_seconds: lag}, %{})
    folded
  end

  defp lag([]), do: 0

  defp lag(batches) do
    oldest = Enum.min_by(batches, & &1.received_at, DateTime).received_at
    DateTime.diff(DateTime.utc_now(), oldest)
  end

  @doc """
  Folds the records of a batch older than the raw retention, kept nowhere
  raw. A folded marker without records holds its source and sequence in the
  default partition until the raw retention passes, so a replay within it
  folds nothing.
  """
  @spec fold_late(Lagrange.Observability.Source.t(), integer(), [map()]) :: :ok
  def fold_late(source, seq, records) do
    {:ok, :ok} =
      Lagrange.Resource.repo().transaction(fn ->
        %{num_rows: marked} =
          Lagrange.Resource.repo().query!(
            """
            INSERT INTO observability_batches (seq, source_id, received_at, payload, folded_at)
            VALUES ($1, $2, now() AT TIME ZONE 'utc', '{"records": []}', now() AT TIME ZONE 'utc')
            ON CONFLICT (source_id, seq) DO NOTHING
            """,
            [seq, Ecto.UUID.dump!(source.id)]
          )

        if marked == 1, do: fold(source.name, records, %{}), else: :ok
      end)

    :ok
  end

  @doc "Removes source minute rollups past 14 days and hour rollups past 400 days."
  @spec prune(DateTime.t()) :: :ok
  def prune(now \\ DateTime.utc_now()) do
    names =
      Lagrange.Observability.Source
      |> Ash.Query.select([:name])
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.name)

    cutoff = DateTime.add(now, -@source_minutes_days, :day)

    Rollup
    |> Ash.Query.filter(node in ^names)
    |> Ash.bulk_destroy!(:prune, %{cutoff: cutoff},
      authorize?: false,
      strategy: [:atomic],
      return_errors?: true
    )

    Lagrange.Resource.repo().query!(
      "DELETE FROM observability_hour_rollups WHERE hour < $1",
      [DateTime.add(now, -@hour_days, :day)]
    )

    :ok
  end

  defp records(%{payload: %{"kind" => "metrics", "records" => records}}) when is_list(records),
    do: records

  defp records(_batch), do: []

  defp previous(source_id, before) do
    Batch
    |> Ash.Query.filter(
      source_id == ^source_id and not is_nil(folded_at) and seq < ^before and
        fragment("? ->> 'kind' = 'metrics'", payload)
    )
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
    |> Enum.flat_map(&records/1)
    |> points()
    |> Enum.filter(&match?(%{kind: :sum}, &1))
    |> Enum.reduce(%{}, &Map.put(&2, {&1.metric, &1.tags_key}, &1.raw))
  end

  defp fold(node, records, previous) do
    minutes = minutes(points(records), previous)

    Enum.each(minutes, fn {{metric, minute, tags_key}, row} ->
      write(node, metric, minute, tags_key, row)
    end)

    minutes
    |> Enum.map(fn {{metric, minute, tags_key}, _row} -> {metric, hour(minute), tags_key} end)
    |> Enum.uniq()
    |> Enum.each(fn {metric, hour, tags_key} -> write_hour(node, metric, hour, tags_key) end)
  end

  defp points(records) do
    for %{"kind" => "metric", "name" => name, "type" => type} = record <- records,
        is_binary(name) and name != "",
        point = point(type, record),
        point != nil do
      tags = Map.get(record, "attributes") || %{}
      Map.merge(point, %{metric: name, tags: tags, tags_key: tags_key(tags), time: time(record)})
    end
    |> Enum.sort_by(& &1.time)
  end

  defp point("gauge", %{"value" => value}) when is_number(value),
    do: %{kind: :gauge, raw: value / 1}

  defp point("sum", %{"value" => value} = record) when is_number(value),
    do: %{kind: if(record["monotonic"] == false, do: :gauge, else: :sum), raw: value / 1}

  defp point("histogram", %{"value" => %{"count" => count} = value}) when is_integer(count),
    do: %{
      kind: :distribution,
      raw: %{
        count: count,
        sum: if(is_number(value["sum"]), do: value["sum"] / 1, else: 0.0),
        bounds: Enum.filter(List.wrap(value["bounds"]), &is_number/1),
        buckets: Enum.map(List.wrap(value["buckets"]), &(&1 || 0))
      }
    }

  defp point(_type, _record), do: nil

  defp minutes(points, previous) do
    {rows, _last} =
      Enum.reduce(points, {%{}, previous}, fn point, {rows, last} ->
        key = {point.metric, minute(point.time), point.tags_key}
        {row, last} = add(Map.get(rows, key), point, last)
        {Map.put(rows, key, row), last}
      end)

    rows
  end

  defp add(row, %{kind: :sum} = point, last) do
    increase =
      case Map.fetch(last, {point.metric, point.tags_key}) do
        {:ok, before} when point.raw >= before -> point.raw - before
        {:ok, _reset} -> point.raw
        :error -> 0.0
      end

    row = row || %{kind: :sum, tags: point.tags, count: 0, value: 0.0}

    {%{row | count: row.count + 1, value: row.value + increase},
     Map.put(last, {point.metric, point.tags_key}, point.raw)}
  end

  defp add(row, %{kind: :gauge, raw: value} = point, last) do
    row = row || %{kind: :gauge, tags: point.tags, count: 0, value: 0.0, min: value, max: value}

    {%{
       row
       | count: row.count + 1,
         value: row.value + value,
         min: min(row.min, value),
         max: max(row.max, value)
     }, last}
  end

  defp add(row, %{kind: :distribution, raw: raw} = point, last) do
    row =
      row ||
        %{
          kind: :distribution,
          tags: point.tags,
          count: 0,
          value: 0.0,
          bounds: raw.bounds,
          buckets: []
        }

    {%{
       row
       | count: row.count + raw.count,
         value: row.value + raw.sum,
         buckets: sum_lists(row.buckets, raw.buckets)
     }, last}
  end

  defp write(node, metric, minute, tags_key, row) do
    kept =
      Rollup
      |> Ash.Query.filter(
        metric == ^metric and minute == ^minute and node == ^node and tags_key == ^tags_key
      )
      |> Ash.read_one!(authorize?: false)

    Lagrange.Observability.record_rollup!(
      Map.merge(merge(kept, row), %{
        metric: metric,
        minute: minute,
        node: node,
        tags: row.tags,
        tags_key: tags_key
      }),
      authorize?: false
    )
  end

  defp merge(nil, row),
    do: %{
      kind: row.kind,
      count: row.count,
      value: row.value,
      min: Map.get(row, :min),
      max: Map.get(row, :max),
      bounds: Map.get(row, :bounds, []),
      buckets: Map.get(row, :buckets, [])
    }

  defp merge(kept, row),
    do: %{
      kind: row.kind,
      count: kept.count + row.count,
      value: (kept.value || 0.0) + row.value,
      min: least(kept.min, Map.get(row, :min)),
      max: most(kept.max, Map.get(row, :max)),
      bounds: Map.get(row, :bounds, kept.bounds),
      buckets: sum_lists(kept.buckets, Map.get(row, :buckets, []))
    }

  defp write_hour(node, metric, hour, tags_key) do
    minutes =
      Rollup
      |> Ash.Query.filter(
        metric == ^metric and node == ^node and tags_key == ^tags_key and minute >= ^hour and
          minute < ^DateTime.add(hour, 3600)
      )
      |> Ash.read!(authorize?: false)

    first = hd(minutes)

    HourRollup
    |> Ash.Changeset.for_create(
      :record,
      %{
        metric: metric,
        hour: hour,
        node: node,
        tags: first.tags,
        tags_key: tags_key,
        kind: first.kind,
        count: Enum.sum_by(minutes, & &1.count),
        value: Enum.sum_by(minutes, &(&1.value || 0.0)),
        min: minutes |> Enum.map(& &1.min) |> Enum.reduce(nil, &least/2),
        max: minutes |> Enum.map(& &1.max) |> Enum.reduce(nil, &most/2)
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  defp mark([]), do: :ok

  defp mark(ids) do
    Lagrange.Resource.repo().query!(
      "UPDATE observability_batches SET folded_at = now() AT TIME ZONE 'utc' WHERE id = ANY($1::uuid[])",
      [Enum.map(ids, &Ecto.UUID.dump!/1)]
    )

    :ok
  end

  defp sum_lists([], b), do: b
  defp sum_lists(a, []), do: a

  defp sum_lists(a, b) when length(a) == length(b),
    do: Enum.zip_with(a, b, &(&1 + &2))

  defp sum_lists(_a, b), do: b

  defp least(nil, b), do: b
  defp least(a, nil), do: a
  defp least(a, b), do: min(a, b)

  defp most(nil, b), do: b
  defp most(a, nil), do: a
  defp most(a, b), do: max(a, b)

  defp time(%{"time" => nanos}) when is_integer(nanos), do: div(nanos, 1_000_000_000)
  defp time(_record), do: System.system_time(:second)

  defp minute(seconds), do: DateTime.from_unix!(seconds - rem(seconds, 60))

  defp hour(minute), do: %{minute | minute: 0, second: 0}

  defp tags_key(tags),
    do: tags |> Enum.sort() |> Enum.map_join(",", fn {key, value} -> "#{key}=#{value}" end)
end
