defmodule Lagrange.Observability.SeriesTest do
  @moduledoc "A series is read at the finest resolution its range allows (`observability/FR-019`)."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch

  @metric "system.cpu.utilization"

  defp source(interval) do
    Observability.enroll_source!(
      "series-#{System.unique_integer([:positive])}",
      :server,
      "ops",
      %{interval_seconds: interval},
      authorize?: false
    )
  end

  defp fill(table, column, source, unit, count) do
    Repo.query!(
      """
      INSERT INTO #{table} (metric, #{column}, node, tags, tags_key, kind, count, value, min, max)
      SELECT $1, date_trunc($4, now() AT TIME ZONE 'utc') - make_interval(secs => g * $5::bigint),
             $2, '{}'::jsonb, '', 'gauge', 1, 0.5, 0.5, 0.5
      FROM generate_series(0, $3::int - 1) g
      """,
      [@metric, source.name, count, if(unit == 60, do: "minute", else: "hour"), unit]
    )
  end

  defp send_raw(source, at) do
    Batch
    |> Ash.Changeset.for_create(
      :receive,
      %{
        source_id: source.id,
        seq: DateTime.to_unix(at, :microsecond),
        payload: %{
          "kind" => "metrics",
          "records" => [
            %{
              "kind" => "metric",
              "name" => @metric,
              "type" => "gauge",
              "time" => DateTime.to_unix(at, :nanosecond),
              "value" => 0.5,
              "attributes" => %{}
            }
          ]
        }
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  @tag scenario: "observability/FR-019/S1"
  test "the range picks the resolution" do
    source = source(10)
    send_raw(source, DateTime.add(DateTime.utc_now(), -60))
    fill("observability_rollups", "minute", source, 60, 7 * 1440)
    fill("observability_hour_rollups", "hour", source, 3600, 90 * 24)

    for {seconds, resolution} <- [{3600, :raw}, {7 * 86_400, :minute}, {90 * 86_400, :hour}] do
      series = Observability.series(@metric, source, seconds)
      assert series.resolution == resolution
      assert series.points != []
      assert length(series.points) <= 2_000
    end
  end

  @tag scenario: "observability/FR-019/S2"
  test "too many points move it coarser" do
    source = source(1)
    now = DateTime.utc_now() |> DateTime.truncate(:second) |> Map.put(:second, 0)
    fill("observability_rollups", "minute", source, 60, 360)

    series =
      Observability.series(@metric, source, {DateTime.add(now, -359 * 60), DateTime.add(now, 60)})

    assert series.resolution == :minute
    assert length(series.points) == 360
  end

  @tag scenario: "observability/FR-019/S3"
  test "a silent source reads empty" do
    assert %{resolution: :raw, points: []} =
             Observability.series("never.sent", source(10), 3600)
  end
end
