defmodule LagrangeAdminWeb.DashboardTest do
  @moduledoc "The operator's dashboard over `Lagrange.Observability.Telemetry` (`observability/FR-009`, `platform/FR-094`)."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Observability.Telemetry

  defp names(metrics), do: Enum.map(metrics, &Enum.join(&1.name, "."))

  @tag signed_in: :operator
  @tag subject: "platform/FR-094/the-dashboard-shows-the-platform-metrics"
  test "the metrics page renders for an operator and lists every derived metric", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/dashboard/metrics?nav=phoenix")
    assert html =~ "phoenix.endpoint.stop.duration"

    listed = names(Telemetry.metrics())
    derived = names(Lagrange.Observability.metrics())

    assert derived != []
    assert derived -- listed == []

    platform = Enum.filter(Enum.uniq(listed), &String.starts_with?(&1, "lagrange."))
    assert :ok = Lagrange.Observability.Names.check(platform)
  end
end
