defmodule LagrangeAdminWeb.ObservabilityLiveTest do
  @moduledoc """
  `observability/FR-009` -- an operator sees a firing alert and each
  objective's budget left; an alert resolved over 7 days ago is not listed.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  @tag subject: "LagrangeAdminWeb.ObservabilityLive/a-firing-alert-and-an-objective-s"
  test "a firing alert and an objective's budget left are shown, an old resolved alert is not",
       ctx do
    now = DateTime.utc_now()
    tag = System.unique_integer([:positive])

    firing =
      Lagrange.Observability.fire_alert!(
        %{
          rule: "axonn.slo.test.firing#{tag}.success",
          resolves: :condition,
          burn: 20.0,
          fired_at: now
        },
        authorize?: false
      )

    old =
      Lagrange.Observability.fire_alert!(
        %{
          rule: "axonn.slo.test.old#{tag}.success",
          resolves: :condition,
          burn: 15.0,
          fired_at: DateTime.add(now, -9, :day)
        },
        authorize?: false
      )

    Lagrange.Observability.resolve_alert!(
      old,
      %{burn: 0.0, resolved_at: DateTime.add(now, -8, :day)},
      authorize?: false
    )

    {:ok, view, _html} = live(ctx.conn, "/observability")

    assert has_element?(view, "#alert-#{firing.id}[data-state=firing]", firing.rule)
    refute has_element?(view, "#alert-#{old.id}")
    assert has_element?(view, "#objectives", "Budget left")
    assert has_element?(view, "#objectives td", "%")
  end
end
