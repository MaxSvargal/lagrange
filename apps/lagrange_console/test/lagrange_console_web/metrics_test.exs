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

  @tag scenario: "monitoring-console/FR-023/S1"
  test "a state figure counts its changes in the range", %{conn: conn} do
    dev1 = source("dev1") |> received()
    run = %{"gate" => "precommit", "repo" => "lagrange", "since" => ago(7200)}

    for {status, hours} <- [{"running", 30}, {"closed", 20}, {"running", 10}, {"closed", 1}] do
      at = DateTime.add(DateTime.utc_now(), -hours * 3600)
      state(dev1, "gate.run/g1", Map.put(run, "status", status), at)
    end

    html = conn |> operator_conn() |> get(~p"/metrics?range=1d") |> html_response(200)

    assert text(html, ~s([data-figure="gate-runs"] .count)) == "3"
    assert text(html, ~s([data-figure="gate-runs"] [data-writer])) =~ "Gatehouse.GateRuns"
  end

  @tag scenario: "monitoring-console/FR-023/S1"
  test "a figure with no writer says so and one with a writer says none arrived", %{
    conn: conn
  } do
    source("dev1") |> received()
    html = conn |> operator_conn() |> get(~p"/metrics?range=1d") |> html_response(200)

    assert text(html, ~s([data-figure="land-batches"] .miss)) =~ "no writer reports it yet"
    assert text(html, ~s([data-figure="gate-runs"] .miss)) =~ "none arrived in this range"
    refute html =~ "not reported yet"
  end

  @tag scenario: "monitoring-console/FR-023/S2"
  test "every kind a page reads is in the catalog" do
    read =
      LagrangeConsole.Work.kinds() ++
        LagrangeConsole.Waits.kinds() ++
        LagrangeConsole.Delivery.kinds() ++
        Map.values(LagrangeConsole.Figures.metrics()) ++
        ~w(openspec.change account.limit loop_turn)

    listed = LagrangeConsole.Catalog.keys()
    assert Enum.uniq(read) -- listed == []
    assert "lane.run" in listed and "task_landed" in listed
  end
end
