defmodule Axonn.Observability.ObjectivesTest do
  @moduledoc """
  `observability/FR-005`: a rule fires only when both windows of one burn
  exceed it, records one `:notify_operators` per firing, and a long window
  burning over a clean short one fires nothing.
  """
  use Axonn.Observability.DataCase, async: true

  require Ash.Query

  alias Axonn.Effects.Run
  alias Axonn.Observability.Alert
  alias Axonn.Observability.AlertRule

  setup do
    tag = System.unique_integer([:positive])
    target = "axonn.test.objective#{tag}"

    rule = %AlertRule{
      name: "axonn.slo.test.objective#{tag}.latency.p95",
      target: target,
      metric: target <> ".duration",
      objective: {:p95, 100},
      budget: 0.05,
      windows: [
        %{burn: 14.4, long: 3_600, short: 300},
        %{burn: 6.0, long: 21_600, short: 1_800}
      ]
    }

    {:ok, rule: rule, now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  @tag subject: "Axonn.Observability/burn-20-over-both-fast"
  test "a burn of 20 over both fast windows fires once and notifies once", ctx do
    slow_minute(ctx.rule, DateTime.add(ctx.now, -120, :second))

    assert [%{firing?: true}] =
             Axonn.Observability.evaluate_objectives(rules: [ctx.rule], now: ctx.now)

    assert [%{firing?: true}] =
             Axonn.Observability.evaluate_objectives(rules: [ctx.rule], now: ctx.now)

    alert = Ash.get!(Alert, %{rule: ctx.rule.name}, authorize?: false)
    assert alert.state == :firing
    assert_in_delta alert.burn, 20.0, 0.001
    assert notifications(alert.transition_key) == 1
    assert [%{rule: rule}] = Enum.filter(Axonn.Observability.alerts(), &(&1.id == alert.id))
    assert rule == ctx.rule.name
  end

  @tag subject: "Axonn.Observability/long-window-burning-over-clean"
  test "a long window burning over a clean short window fires nothing", ctx do
    slow_minute(ctx.rule, DateTime.add(ctx.now, -40 * 60, :second))

    assert [%{firing?: false}] =
             Axonn.Observability.evaluate_objectives(rules: [ctx.rule], now: ctx.now)

    assert Ash.read!(Ash.Query.filter(Alert, rule == ^ctx.rule.name), authorize?: false) == []
  end

  @tag subject: "Axonn.Observability/budget-left-falls-bad-share"
  test "the budget left falls with the bad share", ctx do
    slow_minute(ctx.rule, DateTime.add(ctx.now, -120, :second))

    assert [%{budget_left: left}] =
             Axonn.Observability.objectives(rules: [ctx.rule], now: ctx.now)

    assert_in_delta left, -19.0, 0.001
  end

  defp slow_minute(rule, minute) do
    Axonn.Observability.record_rollup!(
      %{
        metric: rule.metric,
        minute: minute,
        node: "test",
        kind: :distribution,
        count: 10,
        value: 5_000.0,
        bounds: [100, 500],
        buckets: [0, 0, 10]
      },
      authorize?: false
    )
  end

  defp notifications(key) do
    Run
    |> Ash.Query.filter(effect == "notify_operators" and key == ^key)
    |> Ash.count!(authorize?: false)
  end
end
