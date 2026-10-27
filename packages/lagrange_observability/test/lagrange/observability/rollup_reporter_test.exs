defmodule Lagrange.Observability.RollupReporterTest do
  @moduledoc """
  `observability/FR-005`: the reporter folds a minute of events into one
  rollup row, and the prune deletes rows past their age.
  """
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability.RollupReporter
  alias Lagrange.Observability.Rollup

  @tag subject: "Lagrange.Observability/three-stop-events-one-minute"
  test "three stop events in one minute flush to one row with their buckets" do
    tag = System.unique_integer([:positive])
    event = [:lagrange, :test, :"rollup#{tag}", :stop]
    name = :"rollup_reporter_#{tag}"
    metric_name = "axonn.test.rollup#{tag}.stop.duration"

    metric =
      Telemetry.Metrics.distribution(metric_name,
        event_name: event,
        measurement: :duration,
        reporter_options: [buckets: [100, 500]]
      )

    start_supervised!({RollupReporter, name: name, metrics: [metric]})

    for duration <- [50, 300, 900], do: :telemetry.execute(event, %{duration: duration}, %{})

    now = System.system_time(:second)
    assert RollupReporter.flush(name, before: now - rem(now, 60) + 60) == 1

    [row] =
      Rollup
      |> Ash.Query.filter(metric == ^metric_name)
      |> Ash.read!(authorize?: false)

    assert row.kind == :distribution
    assert row.count == 3
    assert row.bounds == [100, 500]
    assert row.buckets == [1, 1, 1]
    assert row.value == 1250.0
  end

  @tag subject: "Lagrange.Observability/prune-deletes-rows-older-than"
  test "the prune deletes rows older than its age and keeps the rest" do
    metric = "axonn.test.prune#{System.unique_integer([:positive])}.count"
    old = DateTime.add(DateTime.utc_now(), -40, :day) |> DateTime.truncate(:second)
    fresh = DateTime.add(DateTime.utc_now(), -1, :day) |> DateTime.truncate(:second)

    for minute <- [old, fresh] do
      Lagrange.Observability.record_rollup!(
        %{metric: metric, minute: minute, node: "n", kind: :counter, count: 1, value: 1.0},
        authorize?: false
      )
    end

    :ok = Lagrange.Observability.prune_rollups(older_than_days: 35)

    assert [%{minute: ^fresh}] =
             Rollup
             |> Ash.Query.filter(metric == ^metric)
             |> Ash.read!(authorize?: false)
  end
end
