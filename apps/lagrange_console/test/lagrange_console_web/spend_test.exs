# protects: monitoring-console/FR-005 the Spend page shows tokens and dollars per account, change and day
defmodule LagrangeConsoleWeb.SpendTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @tag scenario: "monitoring-console/FR-005/S1"
  test "an account near its limit is marked", %{conn: conn} do
    dev1 = source("dev1") |> received()
    state(dev1, "account.limit/team-1", %{"status" => "known", "used" => 0.4, "window" => "week"})

    state(dev1, "account.limit/team-2", %{"status" => "known", "used" => 0.92, "window" => "week"})

    turn(dev1, days_ago(1), "lagrange", "c1", 1000, %{"usd" => 0.5})

    html = conn |> operator_conn() |> get(~p"/spend") |> html_response(200)

    assert count(html, ~s([data-account="team-2"].near)) == 1
    assert text(html, ~s([data-account="team-2"] .used)) == "92 %"
    assert count(html, ~s([data-account="team-1"].near)) == 0
  end
end
