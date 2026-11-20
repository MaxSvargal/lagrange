# protects: monitoring-console/FR-011 the Delivery page shows how work flows from approval to main
defmodule LagrangeConsoleWeb.DeliveryTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @dims %{"repo" => "lagrange", "change" => "c1", "lane" => "lane-1"}

  defp minutes_ago(minutes), do: DateTime.add(DateTime.utc_now(), -minutes * 60)

  defp red(source, n, data) do
    event(
      source,
      minutes_ago(n * 10),
      "gate_run",
      Map.merge(%{"gate" => "precommit", "status" => "failed", "failed" => ["credo"]}, data),
      Map.put(@dims, "id", "run-#{n}")
    )
  end

  defp page(conn) do
    conn = operator_conn(conn)
    assert get(conn, ~p"/delivery?range=7d") |> html_response(200) =~ "delivery-loading"
    {:ok, _view, html} = live(conn, ~p"/delivery?range=7d")
    html
  end

  @tag scenario: "monitoring-console/FR-011/S1"
  test "false reds are shown apart", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..6, do: red(dev1, n, %{})

    for n <- 7..9 do
      red(dev1, n, %{})

      event(
        dev1,
        DateTime.add(minutes_ago(n * 10), 60),
        "step_flake",
        %{"gate" => "precommit", "step" => "credo"},
        @dims
      )
    end

    red(dev1, 10, %{"class" => "load"})

    html = page(conn)

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("#reds .legend [data-series]")
           |> LazyHTML.attribute("data-series")
           |> Enum.sort() == ~w(defect flaky overload)

    assert text(html, ~s([data-figure="real-reds"] .v)) == "60 %"
    assert text(html, ~s([data-figure="false-reds"] .v)) == "40 %"
  end

  @tag scenario: "monitoring-console/FR-011/S2"
  test "a figure with no events is not zero", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..3 do
      event(
        dev1,
        minutes_ago(n * 10),
        "gate_step",
        %{"gate" => "precommit", "step" => "compile", "status" => "ok", "seconds" => 40},
        @dims
      )
    end

    html = page(conn)

    assert text(html, ~s([data-figure="lane-setup"] .v)) == "not collected"
    assert text(html, ~s([data-figure="compile"] .v)) == "40 s"
    assert count(html, ~s(#setup tr[data-day] .lane .miss)) > 0
    refute text(html, "#setup .lane") =~ " s"
  end

  @tag scenario: "verification/FR-1354/S2"
  test "landed figures come from task_landed events", %{conn: conn} do
    dev1 = source("dev1") |> received()
    approved = DateTime.to_iso8601(minutes_ago(250))

    for {task, n} <- [{"1.1", 3}, {"1.2", 2}, {"1.3", 1}] do
      event(
        dev1,
        minutes_ago(n * 10),
        "task_landed",
        %{"repo" => "lagrange", "commit" => "m#{task}", "approved_at" => approved},
        Map.merge(@dims, %{"change" => "c", "task" => task})
      )
    end

    event(
      dev1,
      minutes_ago(40),
      "agent_usage",
      %{"model" => "opus-5", "output" => 300_000},
      Map.merge(@dims, %{"change" => "c", "task" => "1.1", "model" => "opus-5"})
    )

    html = page(conn)

    assert text(html, ~s([data-figure="lead-time"] .v)) == "4 h"
    assert text(html, ~s([data-figure="landed-per-day"] .v)) == "0.4"
    assert text(html, ~s([data-figure="tokens-per-task"] .v)) == "100 000"
    assert text(html, ~s(#per-change tr[data-change="c"] .landed)) == "3"
  end
end
