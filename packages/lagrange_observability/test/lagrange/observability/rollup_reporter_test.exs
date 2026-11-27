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
    metric_name = "acme.test.rollup#{tag}.stop.duration"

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

  @tag subject: "Lagrange.Observability/flush-writes-node-and-funnel-rows"
  test "a flush writes the node rows and the funnel counts of every finished minute once" do
    %{name: name, prefix: prefix, funnel: funnel, minute: minute} = funnel_reporter()

    assert RollupReporter.flush(name, before: minute + 120) == 5

    node_rows = rows(prefix <> "%")
    assert Enum.sort(Enum.map(node_rows, & &1.kind)) == [:counter, :last_value, :sum]
    assert Enum.all?(node_rows, &(&1.count == 2))
    assert Enum.find(node_rows, &(&1.kind == :sum)).value == 7.0
    assert Enum.find(node_rows, &(&1.kind == :last_value)).value == 4.0
    assert Enum.all?(node_rows, &(&1.bounds == [] and &1.buckets == []))

    funnel_rows = rows("%.funnel.#{funnel}.reached.count")
    assert Enum.all?(funnel_rows, &(&1.node == "*" and &1.kind == :counter))

    assert Enum.sort(Enum.map(funnel_rows, &{DateTime.to_unix(&1.minute), &1.count, &1.value})) ==
             [{minute, 2, 2.0}, {minute + 60, 1, 1.0}]

    assert RollupReporter.flush(name, before: minute + 120) == 0
  end

  @tag subject: "Lagrange.Observability/failed-flush-loses-nothing"
  test "a flush that raises keeps the minute and the funnel cursor for the next one" do
    %{name: name, prefix: prefix, funnel: funnel, minute: minute} = funnel_reporter()
    test = self()

    spawn(fn ->
      result =
        try do
          RollupReporter.flush(name, before: minute + 120)
        rescue
          error -> {:raised, error}
        end

      send(test, {:flushed, result})
    end)

    assert_receive {:flushed, {:raised, _error}}, 5_000
    assert rows(prefix <> "%") == []

    assert RollupReporter.flush(name, before: minute + 120) == 5
    assert length(rows(prefix <> "%")) == 3
    assert length(rows("%.funnel.#{funnel}.reached.count")) == 2
  end

  @tag subject: "Lagrange.Observability/flush-is-one-statement-per-table"
  test "a flush sends one insert and one grouped select" do
    %{name: name, minute: minute} = funnel_reporter()
    test = self()
    id = {__MODULE__, name}
    event = Repo.config()[:telemetry_prefix] ++ [:query]

    :telemetry.attach(
      id,
      event,
      fn _event, _measurements, %{query: query}, _config -> send(test, {:query, query}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    assert RollupReporter.flush(name, before: minute + 120) == 5

    queries = drain_queries([])
    assert Enum.count(queries, &(&1 =~ ~s(INSERT INTO "observability_rollups"))) == 1

    assert [select] = Enum.filter(queries, &(&1 =~ ~s(FROM "observability_funnel_events")))
    assert select =~ "GROUP BY"
  end

  @tag subject: "Lagrange.Observability/prune-deletes-rows-older-than"
  test "the prune deletes rows older than its age and keeps the rest" do
    metric = "acme.test.prune#{System.unique_integer([:positive])}.count"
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

  defp funnel_reporter do
    tag = System.unique_integer([:positive])
    event = [:lagrange, :test, :"flush#{tag}", :stop]
    name = :"rollup_reporter_#{tag}"
    prefix = "acme.test.flush#{tag}."
    funnel = :"flow#{tag}"

    metrics = [
      Telemetry.Metrics.counter(prefix <> "calls", event_name: event),
      Telemetry.Metrics.sum(prefix <> "total", event_name: event, measurement: :v),
      Telemetry.Metrics.last_value(prefix <> "last", event_name: event, measurement: :v)
    ]

    start_supervised!({RollupReporter, name: name, metrics: metrics, funnels?: true})

    for v <- [3, 4], do: :telemetry.execute(event, %{v: v}, %{})
    now = System.system_time(:second)
    minute = now - rem(now, 60)

    for {tenant, offset} <- [{Ecto.UUID.generate(), 10}, {Ecto.UUID.generate(), 20}, {nil, 70}] do
      %{id: id} =
        Lagrange.Observability.record_funnel_step!(
          %{funnel: funnel, step: :reached, tenant_id: tenant},
          authorize?: false
        )

      id = Ecto.UUID.dump!(id)
      at = DateTime.from_unix!(minute + offset)

      Repo.query!(
        "UPDATE observability_funnel_events SET inserted_at = $1 WHERE id = $2",
        [at, id]
      )
    end

    assert RollupReporter.flush(name, before: minute) == 0
    %{name: name, prefix: prefix, funnel: funnel, minute: minute}
  end

  defp drain_queries(acc) do
    receive do
      {:query, query} -> drain_queries([query | acc])
    after
      0 -> acc
    end
  end

  defp rows(pattern) do
    Rollup
    |> Ash.Query.filter(like(metric, ^pattern))
    |> Ash.read!(authorize?: false)
  end
end
