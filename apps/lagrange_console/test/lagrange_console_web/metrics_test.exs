# protects: monitoring-console/FR-009 the Metrics page lists every figure the platform records and when it last did
defmodule LagrangeConsoleWeb.MetricsTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @tag scenario: "monitoring-console/FR-009/S1"
  test "a figure no source records is marked", %{conn: conn} do
    dev1 = source("dev1")
    metrics(dev1, DateTime.add(DateTime.utc_now(), -5), [{"system.cpu.utilization", 0.3, %{}}])

    conn = operator_conn(conn)
    html = conn |> get(~p"/metrics?range=1d") |> html_response(200)

    assert count(html, ~s([data-figure="disk"] .miss)) == 1
    assert text(html, ~s([data-figure="cpu"] .count)) == "1"
    assert count(html, ~s([data-figure="cpu"] .miss)) == 0

    machines = conn |> get(~p"/machines/dev1") |> html_response(200)
    assert count(machines, "#disks .miss") == 1
  end
end
