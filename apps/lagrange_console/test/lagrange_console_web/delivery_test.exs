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

  defp page(conn),
    do: conn |> operator_conn() |> get(~p"/delivery?range=7d") |> html_response(200)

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
end
