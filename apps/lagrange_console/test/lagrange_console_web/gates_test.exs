# protects: monitoring-console/FR-004 the Gates page shows what each step costs and what it catches
defmodule LagrangeConsoleWeb.GatesTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  defp step(source, minutes_ago, step, status, seconds, tree, extra \\ %{}) do
    event(
      source,
      DateTime.add(DateTime.utc_now(), -minutes_ago * 60),
      "gate_step",
      Map.merge(
        %{
          "gate" => "precommit",
          "step" => step,
          "status" => status,
          "seconds" => seconds,
          "tree" => tree
        },
        extra
      ),
      %{"repo" => "lagrange", "change" => "c-#{tree}", "lane" => "lane-1"}
    )
  end

  defp page(conn, path \\ ~p"/gates") do
    {:ok, _view, html} = conn |> live(path)
    html
  end

  @tag scenario: "monitoring-console/FR-004/S1"
  test "a failing step stands out", %{conn: conn} do
    dev1 = source("dev1") |> received()

    for n <- 1..20,
        do: step(dev1, n * 10, "credo", if(n <= 5, do: "failed", else: "ok"), 10, "t#{n}")

    for n <- 1..80, do: step(dev1, n * 5, "format", "ok", 2, "f#{n}")

    html = page(conn)
    row = ~s(tr[data-step="credo"][data-host="dev1"])

    assert text(html, "#{row} .runs") == "20"
    assert text(html, "#{row} .fail-share") == "25%"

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

    assert text(html, "#{row} .share") == "33%"
    assert text(html, "#{row} .per-catch") == "50 min"
    assert count(html, "#{row} .cpu .miss") == 1
  end

  test "failed runs come 25 to a page", %{conn: conn} do
    dev1 = source("dev1") |> received()
    for n <- 1..30, do: step(dev1, n, "credo", "failed", 1, "t#{n}")
    first = page(conn)
    second = page(build_conn(), ~p"/gates?page=2")

    assert count(first, "#failed [data-failed]") == 25
    assert count(second, "#failed [data-failed]") == 5
    assert text(first, "#failed [data-pager]") =~ "page 1 of 2"
    assert count(first, ~s(#failed a[rel="next"][href*="page=2"])) == 1
    assert text(first, "#failed .sub") =~ "30"
  end

  test "the static render waits for the connected mount", %{conn: conn} do
    dev1 = source("dev1") |> received()
    step(dev1, 5, "credo", "failed", 1, "t1")
    html = conn |> get(~p"/gates") |> html_response(200)

    assert html =~ "gates-loading"
    refute html =~ "data-failed"
  end

  test "each step's outcomes, times and figures", %{conn: conn} do
    dev1 = source("dev1") |> received()
    mac = source("mac") |> received()

    for {seconds, n} <- Enum.with_index([4, 1, 9, 7, 3], 1),
        do:
          step(dev1, n, "compile", "ok", seconds, "c#{n}", %{
            "wait_s" => n,
            "cpu_s" => 2.5,
            "peak_mb" => 100 * n
          })

    step(dev1, 6, "compile", "failed", 20, "c6", %{"wait_s" => 30})
    step(dev1, 7, "compile", "cached", 0, "c7")
    step(dev1, 8, "compile", "skipped", "n/a", "c8")
    step(dev1, 9, "compile", "unaffected", 0, "c9")
    step(dev1, 10, "compile", "warned", 2, "c10")
    step(mac, 11, "compile", "failed", 5, "c6")
    step(mac, 12, "compile", "failed", 5, "m1")
    step(mac, 13, "compile", "failed", 5, "m1")
    step(dev1, 30 * 60, "compile", "ok", 999, "old")

    html = page(conn)
    row = ~s(tr[data-step="compile"][data-host="dev1"])

    cells =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("#{row} td")
      |> Enum.map(&LazyHTML.text/1)

    assert Enum.map(cells, &String.trim/1) == [
             "compile · dev1",
             "10",
             "",
             "10%",
             "3.0 s",
             "4.0 s",
             "20.0 s",
             "10%",
             "1 min",
             "75%",
             "1",
             "1 min",
             "0.3",
             "500"
           ]

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("#{row} .outcomes")
           |> LazyHTML.attribute("title") == ["6 passed · 1 failed · 1 cached · 2 unaffected"]

    mac_row = ~s(tr[data-step="compile"][data-host="mac"])
    assert text(html, "#{mac_row} .runs") == "3"
    assert text(html, "#{mac_row} .alone") == "1"
    assert count(html, "#{mac_row} .cpu .miss") == 1
    assert text(html, ".kpi.warn .v") == "2"
  end

  defp at_step(source, at, data, tree) do
    event(
      source,
      at,
      "gate_step",
      Map.merge(%{"gate" => "precommit", "tree" => tree}, data),
      %{"repo" => "lagrange", "change" => "c-#{tree}", "lane" => "lane-1"}
    )
  end

  defp summary(source, at, entries, tree) do
    event(
      source,
      at,
      "gate_steps",
      %{"gate" => "precommit", "tree" => tree, "steps" => entries},
      %{"repo" => "lagrange", "change" => "c-#{tree}", "lane" => "lane-1"}
    )
  end

  defp cells(html, host) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(tr[data-step="credo"][data-host="#{host}"] td))
    |> Enum.map(&String.trim(LazyHTML.text(&1)))
    |> tl()
  end

  defp failed_at(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(#failed [data-failed][data-step="credo"]))
    |> LazyHTML.attribute("data-at")
  end

  @tag scenario: "monitoring-console/FR-012/S1"
  test "Gates reads the same from rows and from summaries", %{conn: conn} do
    rows = source("rows") |> received()
    sums = source("sums") |> received()
    now = DateTime.truncate(DateTime.utc_now(), :second)

    for n <- 1..20 do
      at = DateTime.add(now, -n * 600)

      if n <= 5 do
        failed = %{"step" => "credo", "status" => "failed", "seconds" => 3}
        at_step(rows, at, failed, "r#{n}")
        at_step(sums, at, failed, "s#{n}")
      else
        at_step(rows, at, %{"step" => "credo", "status" => "ok", "seconds" => 2}, "r#{n}")

        summary(
          sums,
          at,
          [%{"step" => "credo", "status" => "ok", "count" => 1, "seconds" => 2}],
          "s#{n}"
        )
      end
    end

    html = page(conn)
    row = ~s(tr[data-step="credo"][data-host="sums"])

    assert text(html, "#{row} .runs") == "20"
    assert text(html, "#{row} .fail-share") == "25%"
    assert cells(html, "sums") == cells(html, "rows")

    failed = failed_at(html)
    assert length(failed) == 10
    assert failed == Enum.sort(failed, :desc)

    assert failed |> Enum.chunk_every(2) |> Enum.map(&Enum.uniq/1) |> Enum.map(&length/1) ==
             List.duplicate(1, 5)
  end

  @tag scenario: "monitoring-console/FR-012/S1"
  test "a summary entry of several runs counts as that many", %{conn: conn} do
    rows = source("rows") |> received()
    sums = source("sums") |> received()
    now = DateTime.truncate(DateTime.utc_now(), :second)

    for n <- 1..15,
        do:
          at_step(
            rows,
            DateTime.add(now, -n * 60),
            %{"step" => "credo", "status" => "ok", "seconds" => 2},
            "r#{n}"
          )

    summary(
      sums,
      DateTime.add(now, -60),
      [%{"step" => "credo", "status" => "ok", "count" => 15, "seconds" => 30}],
      "s1"
    )

    html = page(conn)

    assert text(html, ~s(tr[data-step="credo"][data-host="sums"] .runs)) == "15"
    assert cells(html, "sums") == cells(html, "rows")
  end

  @tag scenario: "monitoring-console/FR-012/S3"
  test "an estimated time does not break the page", %{conn: conn} do
    dev1 = source("dev1") |> received()
    batch_at = DateTime.add(DateTime.truncate(DateTime.utc_now(), :second), -300)
    seq = DateTime.to_unix(batch_at, :microsecond)

    Lagrange.Observability.Events.put(dev1.id, seq, [
      %{
        "kind" => "event",
        "repo" => "lagrange",
        "envelope" => %{
          "id" => "red-estimated",
          "kind" => "gate_step",
          "at" => "not a time",
          "repo" => "lagrange",
          "data" => %{
            "gate" => "precommit",
            "step" => "credo",
            "status" => "failed",
            "seconds" => 3,
            "tree" => "t1"
          }
        }
      }
    ])

    html = page(conn)

    assert [at] = failed_at(html)
    assert {:ok, at, 0} = DateTime.from_iso8601(at)
    assert DateTime.compare(at, batch_at) == :eq
  end
end
