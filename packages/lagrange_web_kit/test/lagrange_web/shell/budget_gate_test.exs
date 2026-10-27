defmodule LagrangeWeb.Shell.BudgetGateTest do
  @moduledoc "`LagrangeWeb.Shell.BudgetGate`: a hard-limit gate the organization has since left offers the continue (`agents/FR-426`)."
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.BudgetGate

  @facts %{
    gate_id: "g",
    used: 3,
    total: 3,
    more: 0,
    renews_on: ~D[2026-11-01],
    renews_at: nil,
    plan: :free,
    period_used: 10,
    period_included: 10,
    upgrade?: true
  }

  defp render_gate(limit) do
    render_component(&BudgetGate.render/1,
      facts: Map.put(@facts, :limit, limit),
      on_decide: "decide_gate",
      upgrade_path: "/upgrade"
    )
    |> LazyHTML.from_fragment()
  end

  defp text(doc, selector),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()

  @tag subject: "LagrangeWeb.Shell.BudgetGate/limit-left-offers-continue-now"
  test "a gate whose limit was left says so and offers to continue now" do
    doc = render_gate(:limit_left)

    assert text(doc, ~s|[data-part="limit-left"]|) =~ "credits again"
    assert text(doc, "#studio-budget-continue") == "Continue now"
    assert doc |> LazyHTML.query(~s|[data-part="ways-on"]|) |> Enum.to_list() == []
  end

  @tag subject: "LagrangeWeb.Shell.BudgetGate/at-limit-names-ways-on"
  test "a gate still at the limit names the ways on and offers no continue" do
    doc = render_gate(:plan_allowance)

    assert doc |> LazyHTML.query("#studio-budget-continue") |> Enum.to_list() == []
    assert text(doc, ~s|[data-part="ways-on"]|) =~ "Upgrade or buy credits"
  end

  @tag subject: ["LagrangeWeb.Shell.BudgetGate/closes", "studio/FR-536/S1"]
  test "only the notice with no continue closes, so Continue stays reachable (studio/FR-536/S1, S2)" do
    close = &(render_gate(&1) |> LazyHTML.query(~s|[data-part="gate-close"]|) |> Enum.to_list())

    [button] = close.(:plan_allowance)
    assert LazyHTML.attribute(button, "aria-label") == ["Close"]
    assert [click] = LazyHTML.attribute(button, "phx-click")
    assert click =~ "hide"

    assert close.(:run_budget) == []
    assert close.(:limit_left) == []
  end
end
