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
    assert get(conn, ~p"/delivery") |> html_response(200) =~ "delivery-loading"
    {:ok, _view, html} = live(conn, ~p"/delivery")
    html
  end

  defp plot(html, id) do
    [json] =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("##{id}")
      |> LazyHTML.attribute("data-plot")

    JSON.decode!(json)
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

    reds = plot(html, "dReds")

    assert reds["names"]
           |> Enum.zip(Enum.map(reds["matrix"], &Enum.sum/1))
           |> Enum.reject(&(elem(&1, 1) == 0)) ==
             [{"real defect", 6}, {"flaky, passed on rerun", 3}, {"overload", 1}]

    assert text(html, ~s([data-figure="real-reds"] .v)) == "60%"
    assert text(html, ~s([data-figure="false-reds"] .v)) == "40%"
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

    assert count(html, ~s([data-figure="lane-setup"] .v .miss)) == 1
    series = Map.new(plot(html, "dLane")["series"], &{&1["name"], &1["data"]})

    assert Enum.all?(series["lane setup p50"], &is_nil/1)
    assert Enum.all?(series["lane setup p90"], &is_nil/1)
    assert series["compile p50"] |> Enum.reject(&is_nil/1) |> Enum.uniq() == [40]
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

    assert text(html, ~s([data-figure="lead-time"] .v)) == "0.2 d"
    assert text(html, ~s([data-figure="landed-per-day"] .v)) == "0.4"
    assert text(html, ~s([data-figure="tokens-per-task"] .v)) == "100k"
    assert text(html, ~s(#per-change tr[data-change="c"] .landed)) == "3"
    assert Enum.sum(hd(plot(html, "dFlow")["series"])["data"]) == 3
  end

  @tag scenario: "monitoring-console/FR-012/S2"
  test "Delivery reads a month past the raw retention" do
    dev1 = source("dev1") |> received()
    now = DateTime.utc_now()
    from = DateTime.new!(Date.add(DateTime.to_date(now), -29), ~T[00:00:00])

    for day <- 0..29 do
      at = DateTime.add(from, day * 86_400 + 43_200)
      at = if DateTime.compare(at, now) == :gt, do: DateTime.add(now, -60), else: at

      event(
        dev1,
        at,
        "gate_run",
        %{"gate" => "precommit", "status" => "failed", "failed" => ["credo"]},
        Map.put(@dims, "id", "run-#{day}")
      )

      event(
        dev1,
        DateTime.add(at, 30),
        "gate_step",
        %{"gate" => "precommit", "step" => "compile", "status" => "ok", "seconds" => 40},
        Map.put(@dims, "lane", "lane-#{day}")
      )
    end

    cutoff = DateTime.to_unix(DateTime.add(now, -7 * 86_400), :microsecond)

    Lagrange.Resource.repo().query!("DELETE FROM observability_batches WHERE seq < $1", [cutoff])

    events =
      LagrangeConsole.Reads.events(
        LagrangeConsole.Delivery.kinds(),
        DateTime.diff(now, from) + 1,
        nil,
        steps: :per_run
      )

    days = LagrangeConsole.Delivery.build(events, {from, now}).days

    assert length(days) == 30
    assert Enum.all?(days, &(&1.reds.total > 0))
    assert Enum.all?(days, &(is_map(&1.compile) and &1.compile.p50 == 40))
  end
end
