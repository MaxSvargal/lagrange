defmodule Lagrange.Observability.ExperimentCountsTest do
  @moduledoc "Web experiment enrolments and goals roll up per minute, tagged by experiment, variant and goal only (`observability/FR-047`)."
  use Lagrange.Observability.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Observability
  alias Lagrange.Observability.Metrics
  alias Lagrange.Observability.RollupReporter

  @enrolled "lagrange.experiment.enrolled.count"
  @goal "lagrange.experiment.goal.count"

  setup do
    with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: [Acme.Front]]}])
  end

  @tag scenario: "observability/FR-047/S1"
  test "one enrolment and one goal under the variant, and no tag holds the visitor id" do
    metrics =
      Enum.filter(Metrics.all(), &(Enum.take(&1.event_name, 2) == [:lagrange, :experiment]))

    assert Enum.map(metrics, &Enum.join(&1.name, ".")) |> Enum.sort() == [@enrolled, @goal]
    assert Observability.check_names([@enrolled, @goal]) == :ok

    name = :"experiment_counts_#{System.unique_integer([:positive])}"
    start_supervised!({RollupReporter, name: name, metrics: metrics})

    visitor = "aGVsbG8td29ybGQtdmlzaXRvcg"
    metadata = %{experiment: :front, variant: :b, visitor: visitor}
    :telemetry.execute([:lagrange, :experiment, :enrolled], %{count: 1}, metadata)

    :telemetry.execute(
      [:lagrange, :experiment, :goal],
      %{count: 1},
      Map.put(metadata, :goal, :brief)
    )

    now = System.system_time(:second)
    RollupReporter.flush(name, before: now - rem(now, 60) + 60)

    source = %Observability.Source{name: Atom.to_string(node()), interval_seconds: 60}
    range = {DateTime.add(DateTime.utc_now(), -7, :hour), DateTime.add(DateTime.utc_now(), 120)}

    assert %{resolution: :minute, points: [enrolled]} =
             Observability.series(@enrolled, source, range)

    assert %{points: [goal]} = Observability.series(@goal, source, range)

    assert {enrolled.count, enrolled.tags} == {1, %{"experiment" => "front", "variant" => "b"}}

    assert {goal.count, goal.tags} ==
             {1, %{"experiment" => "front", "variant" => "b", "goal" => "brief"}}

    refute visitor in (Map.values(enrolled.tags) ++ Map.values(goal.tags))
  end

  test "totals sum every node, minutes while kept and hours before, each counted once" do
    now = DateTime.utc_now() |> DateTime.truncate(:second) |> Map.put(:second, 0)
    old = now |> DateTime.add(-50, :day) |> Map.put(:minute, 0)
    tags = %{"experiment" => "front", "variant" => "b"}
    row = %{metric: @enrolled, tags: tags, tags_key: "experiment=front,variant=b", kind: :counter}

    for {node, count} <- [{"web-1", 2}, {"web-2", 3}],
        do:
          Observability.record_rollup!(
            Map.merge(row, %{minute: now, node: node, count: count}),
            authorize?: false
          )

    for {hour, count} <- [{old, 7}, {Map.put(now, :minute, 0), 5}],
        do:
          Ash.create!(
            Lagrange.Observability.HourRollup,
            Map.merge(row, %{hour: hour, node: "web-1", count: count}),
            action: :record,
            authorize?: false
          )

    range = {DateTime.add(now, -90, :day), DateTime.add(now, 60)}
    assert Observability.totals(@enrolled, range) == [%{tags: tags, count: 12}]
  end

  test "no declarations derive no experiment metrics" do
    with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: []]}])
    refute Enum.any?(Metrics.all(), &(Enum.take(&1.event_name, 2) == [:lagrange, :experiment]))
  end
end
