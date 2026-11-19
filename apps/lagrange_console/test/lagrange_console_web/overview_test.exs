# protects: monitoring-console/FR-008 the Overview shows what runs now, when it ends, and what lands
defmodule LagrangeConsoleWeb.OverviewTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @tag scenario: "monitoring-console/FR-008/S1"
  test "a running prepush shows when main moves", %{conn: conn} do
    dev1 = source("dev1") |> received()
    state(dev1, "seat.median/prepush", %{"status" => "known", "seconds" => 31 * 60})

    state(dev1, "land.entry/lagrange/land/1118c", %{
      "status" => "landing",
      "position" => 1,
      "change" => "c1",
      "step" => "prepush",
      "step_at" => ago(600)
    })

    for {branch, position} <- [{"lane/a", 2}, {"lane/b", 3}] do
      state(dev1, "land.entry/lagrange/#{branch}", %{
        "status" => "queued",
        "position" => position,
        "change" => branch,
        "step" => nil,
        "step_at" => nil
      })
    end

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    queue = ~s(#landing [data-repo="lagrange"])
    assert text(html, "#{queue} [data-landing]") == "land/1118c"
    assert text(html, "#{queue} [data-step]") == "at prepush"
    assert text(html, "#{queue} [data-step-end]") == "ends in 21 min"
    assert text(html, "#{queue} [data-collecting]") == "2 collecting for the next batch"
  end

  @tag scenario: "monitoring-console/FR-008/S2"
  test "a kind with no history shows no expected end", %{conn: conn} do
    dev1 = source("dev1") |> received()
    since = DateTime.add(DateTime.utc_now(), -900)

    state(dev1, "loop.task_run/t1", %{
      "status" => "running",
      "repo" => "lagrange",
      "change" => "c1",
      "task" => "1.1",
      "since" => DateTime.to_iso8601(since)
    })

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    lane = text(html, ~s(#timeline [data-run="t1"] .ln))
    assert lane =~ "started #{Calendar.strftime(since, "%H:%M")}"
    assert lane =~ "no expected end"
    assert count(html, ~s(#timeline [data-run="t1"] b.eta)) == 0
    assert text(html, ~s(#machine-dev1 [data-run="t1"] .left)) == "no expected end"
  end

  test "a reported run reaches an open Overview", %{conn: conn} do
    dev1 = source("dev1") |> received()
    {:ok, view, _html} = conn |> operator_conn() |> live(~p"/")
    refute has_element?(view, ~s([data-run="t9"]))

    state(dev1, "loop.task_run/t9", %{
      "status" => "running",
      "repo" => "lagrange",
      "change" => "c9",
      "task" => "1.1",
      "since" => ago(60)
    })

    send(view.pid, :reload)
    assert has_element?(view, ~s(#machine-dev1 [data-run="t9"]))
  end
end
