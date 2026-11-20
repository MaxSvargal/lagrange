defmodule Lagrange.Observability.FoldTest do
  @moduledoc "Every metric point is folded into minute and hour rollups of its source (`observability/FR-018`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Fold
  alias Lagrange.Observability.HourRollup
  alias Lagrange.Observability.Rollup

  setup do
    source =
      Observability.enroll_source!("fold-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    minute = DateTime.utc_now() |> DateTime.truncate(:second) |> Map.put(:second, 0)
    %{source: source, minute: minute}
  end

  defp point(name, type, value, at, extra \\ %{}),
    do:
      Map.merge(
        %{
          "kind" => "metric",
          "name" => name,
          "type" => type,
          "time" => DateTime.to_unix(at, :nanosecond),
          "value" => value,
          "attributes" => %{}
        },
        extra
      )

  defp send_batch(source, records) do
    Batch
    |> Ash.Changeset.for_create(
      :receive,
      %{
        source_id: source.id,
        seq: System.unique_integer([:positive, :monotonic]) + System.system_time(:microsecond),
        payload: %{"kind" => "metrics", "records" => records}
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  defp minute_row(source, metric, minute) do
    Rollup
    |> Ash.Query.filter(node == ^source.name and metric == ^metric and minute == ^minute)
    |> Ash.read_one!(authorize?: false)
  end

  defp hour_row(source, metric, minute) do
    hour = %{minute | minute: 0}

    HourRollup
    |> Ash.Query.filter(node == ^source.name and metric == ^metric and hour == ^hour)
    |> Ash.read_one!(authorize?: false)
  end

  defp rows(source) do
    minutes = Rollup |> Ash.Query.filter(node == ^source.name) |> Ash.read!(authorize?: false)
    hours = HourRollup |> Ash.Query.filter(node == ^source.name) |> Ash.read!(authorize?: false)

    Enum.map(minutes ++ hours, &Map.take(&1, [:metric, :count, :value, :min, :max, :kind]))
    |> Enum.sort()
  end

  @tag scenario: "observability/FR-018/S1"
  test "a gauge folds into min, max, sum and count", %{source: source, minute: minute} do
    for {value, second} <- [{0.2, 1}, {0.6, 2}, {0.4, 3}] do
      send_batch(source, [
        point("system.cpu.utilization", "gauge", value, DateTime.add(minute, second))
      ])
    end

    assert Fold.run() >= 3

    row = minute_row(source, "system.cpu.utilization", minute)
    assert %{kind: :gauge, min: 0.2, max: 0.6, count: 3} = row
    assert_in_delta row.value, 1.2, 1.0e-9

    hour = hour_row(source, "system.cpu.utilization", minute)
    assert %{count: 3, min: 0.2, max: 0.6} = hour
    assert_in_delta hour.value, 1.2, 1.0e-9
  end

  @tag scenario: "observability/FR-018/S2"
  test "a counter reset is not a negative increase", %{source: source, minute: minute} do
    send_batch(source, [point("lagrange.loop.turns", "sum", 100, DateTime.add(minute, 1))])
    Fold.run()

    send_batch(source, [
      point("lagrange.loop.turns", "sum", 160, DateTime.add(minute, 2)),
      point("lagrange.loop.turns", "sum", 20, DateTime.add(minute, 3))
    ])

    Fold.run()

    assert %{kind: :sum, value: 80.0} = minute_row(source, "lagrange.loop.turns", minute)
    assert %{value: 80.0} = hour_row(source, "lagrange.loop.turns", minute)
  end

  @tag scenario: "observability/FR-018/S3"
  test "a repeated fold changes nothing", %{source: source, minute: minute} do
    send_batch(source, [
      point("system.cpu.utilization", "gauge", 0.5, DateTime.add(minute, 1)),
      point("lagrange.loop.turns", "sum", 3, DateTime.add(minute, 2))
    ])

    Fold.run()
    first = rows(source)
    assert first != []

    assert Fold.run() == 0
    assert rows(source) == first
  end

  @tag scenario: "observability/FR-018/S3"
  test "a late batch sent twice folds once", %{source: source} do
    at = DateTime.add(DateTime.utc_now(), -8, :day)
    minute = at |> DateTime.truncate(:second) |> Map.put(:second, 0)
    records = [point("system.cpu.utilization", "gauge", 0.5, at)]
    seq = DateTime.to_unix(at, :microsecond)

    assert Fold.fold_late(source, seq, records) == :ok
    assert Fold.fold_late(source, seq, records) == :ok

    assert %{count: 1, value: 0.5} = minute_row(source, "system.cpu.utilization", minute)
    assert %{count: 1, value: 0.5} = hour_row(source, "system.cpu.utilization", minute)
  end
end
