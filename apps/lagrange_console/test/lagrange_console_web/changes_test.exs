# protects: monitoring-console/FR-003 the Changes page puts every change on a schedule with its estimate and its actual cost
defmodule LagrangeConsoleWeb.ChangesTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  defp change(source, name, value, repo \\ "lagrange") do
    state(
      source,
      "openspec.change/#{repo}/#{name}",
      Map.merge(
        %{
          "status" => "approved",
          "level" => "contained",
          "depends_on" => [],
          "ticked" => 0,
          "total" => 5,
          "estimate" => 50_000,
          "approved_by" => "orchestrator",
          "status_since" => ago(3600)
        },
        value
      )
    )
  end

  defp paced(source) do
    change(source, "p", %{
      "status" => "archived",
      "estimate" => 100_000,
      "status_since" => DateTime.to_iso8601(days_ago(2))
    })

    turn(source, days_ago(4), "lagrange", "p", 50_000)
    turn(source, days_ago(3), "lagrange", "p", 50_000)
  end

  defp at(html, selector, attribute) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> LazyHTML.attribute(attribute)
    |> hd()
  end

  defp moment(html, selector, attribute) do
    {:ok, at, _offset} = DateTime.from_iso8601(at(html, selector, attribute))
    at
  end

  defp road(html), do: html |> at("#road", "data-plot") |> JSON.decode!()

  defp page(conn), do: conn |> get(~p"/changes") |> html_response(200)

  @tag scenario: "monitoring-console/FR-003/S1"
  test "a blocked change names its blocker", %{conn: conn} do
    dev1 = source("dev1") |> received()
    paced(dev1)
    change(dev1, "a", %{"status" => "draft"})

    change(dev1, "b", %{
      "depends_on" => ["a"],
      "status_since" => DateTime.to_iso8601(days_ago(9))
    })

    html = page(conn)
    row = ~s([data-change="b"])

    assert count(html, "#{row} .mark.stale") == 1
    assert count(html, "#{row} .mark.waiting") == 1
    assert text(html, "#{row} [data-blocker]") == "a"
    assert at(html, row, "data-start") == at(html, ~s([data-change="a"]), "data-end")
  end

  @tag scenario: "monitoring-console/FR-003/S2"
  test "a change whose dependencies are done is ready", %{conn: conn} do
    dev1 = source("dev1") |> received()
    change(dev1, "a", %{"status" => "archived", "ticked" => 5})
    change(dev1, "c", %{"depends_on" => ["a"], "approved_by" => "person"})

    html = page(conn)
    row = ~s([data-change="c"])

    assert count(html, "#{row} .mark.ready") == 1
    assert count(html, "#{row} .mark.waiting") == 0
    assert text(html, "#{row} .tasks") == "0/5"
    assert text(html, "#{row} .approved-by") == "person"
  end

  @tag scenario: "monitoring-console/FR-003/S3"
  test "a running change forecasts its end from measured cost", %{conn: conn} do
    dev1 = source("dev1") |> received()

    change(dev1, "x", %{
      "status" => "archived",
      "estimate" => 100_000,
      "ticked" => 5,
      "status_since" => DateTime.to_iso8601(days_ago(10))
    })

    turn(dev1, days_ago(13), "lagrange", "x", 60_000)
    turn(dev1, days_ago(11), "lagrange", "x", 60_000)

    change(dev1, "d", %{"status" => "in-progress", "estimate" => 100_000, "ticked" => 3})
    turn(dev1, days_ago(1.5), "lagrange", "d", 30_000)
    turn(dev1, days_ago(1), "lagrange", "d", 30_000)

    html = page(conn)
    row = ~s([data-change="d"])

    assert text(html, "#{row} .spent") == "60k"
    assert text(html, "#{row} .estimate") == "100k"

    days = DateTime.diff(moment(html, row, "data-end"), DateTime.utc_now()) / 86_400
    assert_in_delta days, 1.5, 0.02
  end

  @tag scenario: "monitoring-console/FR-003/S4"
  test "the longest chain is the critical path", %{conn: conn} do
    dev1 = source("dev1") |> received()
    paced(dev1)
    change(dev1, "a", %{})
    change(dev1, "b", %{"depends_on" => ["a"]})
    change(dev1, "c", %{"depends_on" => ["b"]})
    change(dev1, "e", %{"estimate" => 20_000})

    html = page(conn)

    critical =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("[data-change][data-critical]")
      |> LazyHTML.attribute("data-change")

    assert Enum.sort(critical) == ["a", "b", "c"]
    links = road(html)["links"]
    assert length(links) == 2
    assert Enum.all?(links, &(List.last(&1) == 1))
  end

  test "a change's tokens spent come from its state once its turns expired", %{conn: conn} do
    dev1 = source("dev1") |> received()
    change(dev1, "old", %{"status" => "archived", "spent_tokens" => 70_000})

    html = conn |> get(~p"/changes") |> html_response(200)

    assert text(html, ~s([data-change="old"] .spent)) == "70k"
  end

  test "the estimate chart with nothing spent is an empty state", %{conn: conn} do
    dev1 = source("dev1") |> received()
    change(dev1, "a", %{})

    html = page(conn)

    plot = html |> at("#estAct", "data-plot") |> JSON.decode!()
    assert plot["points"] == []
    assert plot["words"]["empty"] == "no data in this range"

    paced(dev1)
    plot = conn |> page() |> at("#estAct", "data-plot") |> JSON.decode!()
    assert [%{"name" => "p", "est" => 100, "val" => 100, "done" => true}] = plot["points"]
    assert plot["bar"] == %{"names" => ["p"], "vals" => [1.0]}
  end
end
