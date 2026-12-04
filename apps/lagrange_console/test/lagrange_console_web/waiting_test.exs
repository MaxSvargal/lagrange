# protects: monitoring-console/FR-002 the Waiting page splits what waits by who can answer it and how long it waits
defmodule LagrangeConsoleWeb.WaitingTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  setup do
    %{dev1: source("dev1") |> received()}
  end

  defp item(source, id, addressee, kind, seconds, repo \\ "lagrange") do
    state(source, "loop.item/#{id}", %{
      "status" => "open",
      "repo" => repo,
      "kind" => kind,
      "addressee" => addressee,
      "change" => "c-#{id}",
      "since" => ago(seconds)
    })
  end

  @tag scenario: "monitoring-console/FR-002/S1"
  test "an old hold is first and overdue", %{conn: conn, dev1: dev1} do
    state(dev1, "loop.ask/r1", %{
      "status" => "open",
      "repo" => "lagrange",
      "change" => "c1",
      "task" => "2.1",
      "addressee" => "orchestrator",
      "since" => ago(2 * 3600)
    })

    state(dev1, "loop.hold/h1", %{
      "status" => "open",
      "repo" => "lagrange",
      "target" => "change:c2",
      "by" => "runner",
      "lifts" => "resume",
      "addressee" => "person",
      "since" => ago(30 * 3600)
    })

    html = conn |> get(~p"/waiting") |> html_response(200)

    assert ["h1", "r1"] ==
             html
             |> LazyHTML.from_document()
             |> LazyHTML.query("#waits li[data-wait]")
             |> LazyHTML.attribute("data-wait")

    assert count(html, ~s(#waits li[data-wait="h1"].overdue)) == 1

    assert text(html, ~s(#waits li[data-wait="h1"] code)) ==
             "mix lagrange.loop resume --change c2"

    assert count(html, ~s(#waits li[data-wait="r1"].overdue)) == 0
  end

  @tag scenario: "monitoring-console/FR-002/S2"
  test "a change request waits on a person, a plan approval does not", %{conn: conn, dev1: dev1} do
    for n <- 1..4, do: item(dev1, "cr#{n}", "person", "change_request", n * 60)
    for n <- 1..26, do: item(dev1, "pa#{n}", "orchestrator", "plan_approval", n * 61)

    html = conn |> get(~p"/waiting") |> html_response(200)
    assert text(html, "[data-open]") == "30"
    assert text(html, "[data-person]") == "4 person only"
    assert text(html, "[data-orchestrator]") == "26 orchestrator can"
    assert count(html, "#waits li[data-wait]") == 25

    for chart <- ~w(wAnswer wAge wTime),
        do: assert(count(html, ~s(##{chart}[phx-hook="Chart"])) == 1)

    second = conn |> get(~p"/waiting?page=2") |> html_response(200)
    assert count(second, "#waits li[data-wait]") == 5

    {:ok, view, _html} = live(conn, ~p"/waiting?page=2&who=person")
    assert view |> element("#waits") |> render() |> count("li[data-wait]") == 4
  end

  @tag scenario: "monitoring-console/FR-002/S3"
  test "the wait reads per addressee", %{conn: conn, dev1: dev1} do
    for {id, hours} <- [{"p1", 2}, {"p2", 20}, {"p3", 50}],
        do: item(dev1, id, "person", "change_request", hours * 3600)

    for {id, minutes} <- [{"o1", 10}, {"o2", 30}],
        do: item(dev1, id, "orchestrator", "plan_approval", minutes * 60)

    html = conn |> get(~p"/waiting") |> html_response(200)

    assert text(html, "[data-median-person]") == "20 h"
    assert text(html, "[data-median-orchestrator]") == "10 min"
    assert text(html, "[data-oldest]") == "2.1 d"
    assert text(html, "[data-overdue]") == "1"
  end
end
