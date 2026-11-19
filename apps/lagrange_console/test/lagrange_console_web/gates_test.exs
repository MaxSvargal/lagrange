# protects: monitoring-console/FR-004 the Gates page shows what each step costs and what it catches
defmodule LagrangeConsoleWeb.GatesTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  defp step(source, minutes_ago, step, status, seconds, tree) do
    event(
      source,
      DateTime.add(DateTime.utc_now(), -minutes_ago * 60),
      "gate_step",
      %{
        "gate" => "precommit",
        "step" => step,
        "status" => status,
        "seconds" => seconds,
        "tree" => tree
      },
      %{"repo" => "lagrange", "change" => "c-#{tree}", "lane" => "lane-1"}
    )
  end

  defp page(conn), do: conn |> operator_conn() |> get(~p"/gates?range=1d") |> html_response(200)

  @tag scenario: "monitoring-console/FR-004/S1"
  test "a failing step stands out", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..20,
        do: step(dev1, n * 10, "credo", if(n <= 5, do: "failed", else: "ok"), 10, "t#{n}")

    for n <- 1..80, do: step(dev1, n * 5, "format", "ok", 2, "f#{n}")

    html = page(conn)
    row = ~s(tr[data-step="credo"][data-host="dev1"])

    assert text(html, "#{row} .runs") == "20"
    assert text(html, "#{row} .fail-share") == "25 %"

    failed =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query(~s(#failed [data-failed][data-step="credo"]))
      |> LazyHTML.attribute("data-at")

    assert length(failed) == 5
    assert failed == Enum.sort(failed, :desc)
  end

  @tag scenario: "monitoring-console/FR-004/S2"
  test "a step's share of gate time and its cost per catch", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..30,
        do:
          step(dev1, n * 20, "package_tests", if(n <= 6, do: "failed", else: "ok"), 600, "p#{n}")

    for n <- 1..60, do: step(dev1, n * 10, "dialyzer", "ok", 600, "d#{n}")

    html = page(conn)
    row = ~s(tr[data-step="package_tests"])

    assert text(html, "#{row} .share") == "33 %"
    assert text(html, "#{row} .per-catch") == "50 min"
    assert count(html, "#{row} .cpu .miss") == 1
  end
end
