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

    html = conn |> get(~p"/spend") |> html_response(200)

    assert count(html, "#kpi-fullest.crit") == 1
    assert text(html, ~s(#kpi-fullest [data-fullest="team-2"])) == "92%"
    assert %{"names" => ["team-2", "team-1"], "vals" => [92, 40]} = plot(html, "limits")
  end

  test "an archived change's dollars come from its state once its turns expired", %{conn: conn} do
    dev1 = source("dev1") |> received()

    state(dev1, "openspec.change/lagrange/old", %{
      "status" => "archived",
      "spent_tokens" => 90_000,
      "spent_usd" => 2.5
    })

    html = conn |> get(~p"/spend") |> html_response(200)

    assert %{"bar" => %{"names" => ["old"], "vals" => [2.5]}} = plot(html, "perChange")
  end

  defp plot(html, id) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("#" <> id)
    |> LazyHTML.attribute("data-plot")
    |> hd()
    |> JSON.decode!()
  end
end
