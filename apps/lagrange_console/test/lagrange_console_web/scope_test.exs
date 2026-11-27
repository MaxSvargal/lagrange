# protects: monitoring-console/FR-010 one switch narrows every page to a project
defmodule LagrangeConsoleWeb.ScopeTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  defp pick(conn, project, to) do
    conn = post(conn, ~p"/project", %{"project" => project, "to" => to})
    assert redirected_to(conn) == to
    recycle(conn)
  end

  @tag scenario: "monitoring-console/FR-010/S1"
  test "picking a project narrows the counts", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..40 do
      repo = if n <= 15, do: "resher", else: "lagrange"

      state(dev1, "loop.item/i#{n}", %{
        "status" => "open",
        "repo" => repo,
        "kind" => "plan_approval",
        "addressee" => "orchestrator",
        "since" => ago(n * 60)
      })
    end

    staging = source("staging") |> received()

    state(staging, "deploy.run/d1", %{
      "status" => "running",
      "repo" => "lagrange",
      "app" => "lagrange",
      "target" => "staging",
      "since" => ago(60)
    })

    assert count(conn |> get(~p"/") |> html_response(200), "#machine-staging") == 1

    conn = pick(conn, "resher", "/waiting")
    waiting = conn |> get(~p"/waiting") |> html_response(200)
    assert text(waiting, "[data-open]") == "15"

    overview = conn |> get(~p"/") |> html_response(200)
    assert count(overview, "#machine-staging") == 0
    assert text(overview, ~s(header #project [aria-pressed="true"])) == "resher"
  end

  @tag scenario: "monitoring-console/FR-010/S2"
  test "a shared seat keeps only the project's runs", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for {id, repo} <- [{"s1", "lagrange"}, {"s2", "lagrange"}, {"s3", "resher"}] do
      state(dev1, "seat.run/#{id}", %{
        "status" => "running",
        "repo" => repo,
        "label" => "prepush #{repo}",
        "since" => ago(120)
      })
    end

    conn = conn |> pick("resher", "/")
    html = conn |> get(~p"/") |> html_response(200)

    seat = ~s(#machine-dev1 [data-actor="seat"])
    assert text(html, "#{seat} .ac") =~ "slots 1/1"
    assert count(html, "#{seat} [data-run]") == 1
    assert count(html, ~s(#{seat} [data-run="s3"])) == 1

    state(dev1, "account.limit/team-1", %{"status" => "known", "used" => 0.5, "window" => "week"})
    spend = conn |> get(~p"/spend") |> html_response(200)
    assert count(spend, ~s(#limits[data-plot*="team-1"])) == 1

    assert text(spend, "#limits-panel .ph .sub") ==
             "seats are shared, so this does not follow the project switch"
  end

  @tag scenario: "monitoring-console/FR-010/S1"
  test "a hidden lagrange leaves one project and no switch", %{conn: conn} do
    Application.put_env(:lagrange_console, :hide_lagrange, true)
    on_exit(fn -> Application.put_env(:lagrange_console, :hide_lagrange, false) end)
    dev1 = source("dev1") |> received()

    for {repo, n} <- [{"resher", 1}, {"resher", 2}, {"lagrange", 3}] do
      state(dev1, "loop.item/i#{n}", %{
        "status" => "open",
        "repo" => repo,
        "kind" => "plan_approval",
        "addressee" => "orchestrator",
        "since" => ago(n * 60)
      })
    end

    waiting = conn |> pick("lagrange", "/waiting") |> get(~p"/waiting") |> html_response(200)
    assert text(waiting, "[data-open]") == "2"
    assert count(waiting, "header #project") == 0
    assert count(waiting, "header .brand") == 0
  end
end
