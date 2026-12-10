defmodule Lagrange.Observability.Series do
  @moduledoc """
  One metric of one source over a range at the finest resolution it allows
  (`observability/FR-019`): raw batches up to 6 hours, minute rollups up to
  14 days, hour rollups beyond, moved one tier coarser when raw would pass
  2,000 points and stepped so no answer holds more.
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Source

  @max_points 2_000
  @raw_seconds 6 * 3600
  @minute_seconds 14 * 86_400

  @type resolution :: :raw | :minute | :hour
  @type t :: %{resolution: resolution(), points: [map()]}

  @doc "The series of `metric` from `source` between `from` and `to`."
  @spec read(String.t(), Source.t(), {DateTime.t(), DateTime.t()}) :: t()
  def read(metric, %Source{} = source, {from, to}) do
    seconds = max(DateTime.diff(to, from), 1)
    resolution = resolution(seconds, source.interval_seconds)
    %{resolution: resolution, points: points(resolution, metric, source, from, to, seconds)}
  end

  @doc false
  @spec resolution(pos_integer(), pos_integer()) :: resolution()
  def resolution(seconds, interval) do
    cond do
      seconds <= @raw_seconds and div(seconds, interval) <= @max_points -> :raw
      seconds <= @minute_seconds -> :minute
      true -> :hour
    end
  end

  defp points(:raw, metric, source, from, to, _seconds) do
    %{rows: rows} =
      query!(
        """
        SELECT (r ->> 'time')::bigint, r -> 'value', r -> 'attributes'
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
        WHERE b.source_id = $1 AND b.seq >= $2 AND b.seq < $3
          AND r ->> 'kind' = 'metric' AND r ->> 'name' = $4
        ORDER BY 1
        """,
        [
          Ecto.UUID.dump!(source.id),
          DateTime.to_unix(from, :microsecond),
          DateTime.to_unix(to, :microsecond),
          metric
        ]
      )

    for [nanos, value, tags] <- rows, is_integer(nanos) do
      %{time: DateTime.from_unix!(nanos, :nanosecond), value: value, tags: tags || %{}}
    end
  end

  defp points(:minute, metric, source, from, to, seconds),
    do: rolled("observability_rollups", "minute", 60, metric, source, from, to, seconds)

  defp points(:hour, metric, source, from, to, seconds),
    do: rolled("observability_hour_rollups", "hour", 3600, metric, source, from, to, seconds)

  defp rolled(table, column, unit, metric, source, from, to, seconds) do
    step = unit * max(ceil(seconds / unit / @max_points), 1)

    %{rows: rows} =
      query!(
        """
        SELECT floor(extract(epoch FROM #{column}) / $5::bigint)::bigint * $5::bigint AS t, tags_key,
               (array_agg(tags))[1], sum(count)::bigint, sum(value), min(min), max(max)
        FROM #{table}
        WHERE metric = $1 AND node = $2 AND #{column} >= $3 AND #{column} < $4
        GROUP BY t, tags_key
        ORDER BY t, tags_key
        """,
        [metric, source.name, DateTime.to_naive(from), DateTime.to_naive(to), step]
      )

    for [t, _key, tags, count, value, min, max] <- rows do
      %{
        time: DateTime.from_unix!(t),
        tags: tags,
        count: count,
        value: value,
        min: min,
        max: max
      }
    end
  end

  @doc """
  Each tag set's summed count of counter `metric` across every node between
  `from` and `to`: minute rollups while they are kept, hour rollups before.
  """
  @spec totals(String.t(), {DateTime.t(), DateTime.t()}) :: [%{tags: map(), count: integer()}]
  def totals(metric, {from, to}) do
    kept = Lagrange.Observability.Rollup.prune_cutoff() |> DateTime.to_unix() |> div(3600)
    boundary = DateTime.from_unix!((kept + 1) * 3600)

    %{rows: rows} =
      query!(
        """
        SELECT (array_agg(tags))[1], sum(count)::bigint FROM (
          SELECT tags, tags_key, count FROM observability_rollups
          WHERE metric = $1 AND minute >= GREATEST($2::timestamp, $4::timestamp) AND minute < $3
          UNION ALL
          SELECT tags, tags_key, count FROM observability_hour_rollups
          WHERE metric = $1 AND hour >= $2 AND hour < LEAST($3::timestamp, $4::timestamp)
        ) counted
        GROUP BY tags_key
        ORDER BY tags_key
        """,
        [metric, DateTime.to_naive(from), DateTime.to_naive(to), DateTime.to_naive(boundary)]
      )

    for [tags, count] <- rows, do: %{tags: tags, count: count}
  end

  defp query!(sql, params), do: Lagrange.Resource.repo().query!(sql, params)
end
