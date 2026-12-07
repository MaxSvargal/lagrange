# protects: coding-loop/FR-879 status, the brief and the console show overdue plan items
defmodule LagrangeConsoleWeb.WaitingPlanTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @tag scenario: "coding-loop/FR-879/S2"
  test "the console lists a plan subject", %{conn: conn} do
    dev1 = "dev1" |> source() |> received()

    state(dev1, "loop.plan/p1", %{
      "status" => "open",
      "repo" => "lagrange",
      "target" => "change:alpha-change",
      "state" => "overdue",
      "addressee" => "orchestrator",
      "since" => ago(30 * 60)
    })

    html = conn |> get(~p"/waiting?kind=plan") |> html_response(200)

    assert count(html, ~s(#waits li[data-wait="p1"])) == 1
    assert text(html, ~s(#waits li[data-wait="p1"] code)) == "mix lagrange.loop plan done p1"
    assert html =~ "30 min"
  end
end
