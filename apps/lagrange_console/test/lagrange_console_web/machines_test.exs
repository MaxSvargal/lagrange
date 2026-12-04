# protects: monitoring-console/FR-001 machines show their load and the work of each actor on them
defmodule LagrangeConsoleWeb.MachinesTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  defp task(source, id, repo, since, extra \\ %{}) do
    state(
      source,
      "loop.task_run/#{id}",
      Map.merge(
        %{
          "status" => "running",
          "repo" => repo,
          "change" => "c-#{id}",
          "task" => "1.1",
          "since" => since
        },
        extra
      )
    )
  end

  @tag scenario: "monitoring-console/FR-001/S1"
  test "a busy loop host shows its work by loop", %{conn: conn} do
    dev1 = source("dev1", :server, "ops", 10)
    load(dev1)
    state(dev1, "loop.slots/lagrange", %{"status" => "known", "slots" => 4})
    state(dev1, "loop.slots/resher", %{"status" => "known", "slots" => 4})
    task(dev1, "t1", "lagrange", ago(600))
    task(dev1, "t2", "lagrange", ago(300))

    state(dev1, "gate.run/g1", %{
      "status" => "running",
      "repo" => "lagrange",
      "gate" => "precommit",
      "lane" => "lane-1",
      "step" => "credo",
      "since" => ago(60)
    })

    task(dev1, "t3", "resher", ago(120))

    html = conn |> get(~p"/") |> html_response(200)

    card = "#machine-dev1"
    assert text(html, "#{card} .status") == "online"

    for metric <- ~w(cpu memory disk network),
        do: assert(count(html, ~s(#{card} [data-metric="#{metric}"])) == 1)

    assert count(html, ~s(#{card} [data-metric="cpu"] .sp[phx-hook="Chart"])) == 1

    lagrange = ~s(#{card} [data-actor="loop:lagrange"])
    assert text(html, "#{lagrange} .ac") =~ "slots 3/4"
    assert count(html, "#{lagrange} [data-run]") == 3
    assert text(html, ~s(#{lagrange} [data-run="g1"])) =~ "precommit lane-1 · credo"

    resher = ~s(#{card} [data-actor="loop:resher"])
    assert count(html, "#{resher} [data-run]") == 1
    assert count(html, ~s(#{resher} [data-run="t3"])) == 1
  end

  @tag scenario: "monitoring-console/FR-001/S2"
  test "a known machine that never reported is listed", %{conn: conn} do
    source("mac-anna", :workstation, "anna")

    overview = conn |> get(~p"/") |> html_response(200)
    assert text(overview, "#machine-mac-anna .status") == "never reported"
    assert text(overview, "#machine-mac-anna .role") =~ "anna"

    machines = conn |> get(~p"/machines/mac-anna") |> html_response(200)
    assert text(machines, "#machine .status") == "never reported"
    assert text(machines, "#machine .role") =~ "anna"
    assert count(machines, ~s(nav.tabs a[href="/machines/mac-anna"])) == 1
  end

  test "a machine's first batch reaches an open page", %{conn: conn} do
    anna = source("mac-anna", :workstation, "anna")
    {:ok, machines, _html} = live(conn, ~p"/machines/mac-anna")
    {:ok, overview, _html} = live(conn, ~p"/")
    assert machines |> element("#machine .status") |> render() =~ "never reported"

    load(anna)

    Lagrange.Observability.Live.broadcast(
      Lagrange.Observability.Live.source_topic(anna.id),
      {:batch, anna.id, 1}
    )

    for view <- [machines, overview], do: send(view.pid, :reload)
    assert machines |> element("#machine .status") |> render() =~ "online"
    assert overview |> element("#machine-mac-anna .status") |> render() =~ "online"
  end

  @tag scenario: "monitoring-console/FR-001/S3"
  test "an orchestrator and a loop on one machine are two groups", %{conn: conn} do
    mac = source("mac-max", :workstation, "max", 15)
    load(mac)
    state(mac, "seat.median/subagent", %{"status" => "known", "seconds" => 900})
    state(mac, "seat.median/task", %{"status" => "known", "seconds" => 1800})

    state(mac, "agent.run/a1", %{
      "status" => "running",
      "session" => "orch-1",
      "repo" => "lagrange",
      "label" => "explore codemap",
      "since" => ago(300)
    })

    task(mac, "t1", "lagrange", ago(600))

    html = conn |> get(~p"/") |> html_response(200)

    orchestrator = ~s(#machine-mac-max [data-actor="orchestrator:orch-1"])
    loop = ~s(#machine-mac-max [data-actor="loop:lagrange"])
    assert count(html, ~s(#{orchestrator} [data-run="a1"] [data-ends])) == 1
    assert text(html, ~s(#{orchestrator} [data-run="a1"] .left)) =~ "in 10 min"
    assert count(html, ~s(#{loop} [data-run="t1"] [data-ends])) == 1
    assert text(html, ~s(#{loop} [data-run="t1"] .left)) =~ "in 20 min"
    assert count(html, ~s(#{orchestrator} [data-run="t1"])) == 0
  end

  @tag scenario: "monitoring-console/FR-001/S4"
  test "a loop with many runs folds the rest", %{conn: conn} do
    dev1 = source("dev1")
    load(dev1)
    state(dev1, "loop.slots/lagrange", %{"status" => "known", "slots" => 24})
    state(dev1, "seat.median/task", %{"status" => "known", "seconds" => 7200})
    for n <- 1..24, do: task(dev1, "t#{n}", "lagrange", ago(n * 60))

    html = conn |> get(~p"/") |> html_response(200)

    actor = ~s(#machine-dev1 [data-actor="loop:lagrange"])
    assert text(html, "#{actor} .ac") == "24 tasks · slots 24/24"
    assert count(html, "#{actor} > ol.runs > li") == 5
    for n <- 20..24, do: assert(count(html, ~s(#{actor} > ol.runs [data-run="t#{n}"])) == 1)
    assert text(html, "#{actor} details.more summary") == "+19 more running"
    assert count(html, "#{actor} details.more li") == 19
  end

  @tag scenario: "monitoring-console/FR-001/S5"
  test "a machine's page names when its disk fills", %{conn: conn} do
    dev1 = source("dev1")
    load(dev1)
    now = DateTime.utc_now()
    mount = %{"system.filesystem.mountpoint" => "/srv"}
    gb = 1.0e9

    for day <- 0..7 do
      at = DateTime.add(now, -(7 - day) * 86_400 + if(day == 0, do: 300, else: -120))
      used = 400 * gb + 6.5 * gb * DateTime.diff(at, DateTime.add(now, -7 * 86_400)) / 86_400
      rollup(dev1, "system.filesystem.usage", at, used, mount)
      rollup(dev1, "system.filesystem.limit", at, used + 268 * gb, mount)
    end

    html = conn |> get(~p"/machines/dev1") |> html_response(200)
    assert {:ok, _view, _html} = live(conn, ~p"/machines/dev1")

    assert text(html, "#disks .l") =~ "/srv"
    assert text(html, "#disks .s") =~ "268 GB free"
    assert text(html, "#disks .s") =~ "full in ~41 d"
    assert text(html, "#facts [data-fact=cores]") =~ "16"
    assert text(html, "#kpi-load .s") =~ "saturated above 16"
    assert count(html, ~s(#m-load[data-plot*="16 cores"])) == 1

    for id <- ~w(m-cpu m-memory m-disk m-network m-beam m-gantt),
        do: assert(count(html, "##{id}[phx-hook=Chart]") == 1)
  end

  test "the agents of one host are one card with its slot pool and every repository's loop", %{
    conn: conn
  } do
    dev1 = source("dev1", :loop_host)
    resher = source("dev1-resher", :loop_host)
    now = DateTime.add(DateTime.utc_now(), -5)
    metrics(dev1, now, [{"system.cpu.utilization", 0.4, %{"host.name" => "379867.fornex.cloud"}}])

    metrics(resher, now, [
      {"system.cpu.utilization", 0.4, %{"host.name" => "379867.fornex.cloud"}}
    ])

    state(dev1, "loop.slots/379867.fornex.cloud/lagrange", %{"status" => "known", "slots" => 12})
    task(dev1, "t1", "lagrange", ago(60))
    event(resher, now, "gate_step", %{"status" => "ok"}, %{"repo" => "resher"})

    html = conn |> get(~p"/") |> html_response(200)

    assert count(html, "[id^=machine-]") == 1
    card = "#machine-dev1"
    assert text(html, "#{card} [data-pool]") =~ "warm-slot pool"
    assert text(html, ~s(#{card} [data-actor="loop:lagrange"] .ac)) == "1 task · slots 1/12"
    assert count(html, ~s(#{card} [data-actor="loop:resher"])) == 1
    assert count(html, ~s([data-actor="loop:379867.fornex.cloud/lagrange"])) == 0
    assert count(html, ~s(#{card} [data-actor="loop:resher"] [data-quiet])) == 0
    assert text(html, "header") =~ "resher"
  end

  test "a loop host's repository with no events reads no events yet", %{conn: conn} do
    dev1 = source("dev1", :loop_host)
    load(dev1)
    state(dev1, "openspec.change/resher/c1", %{"status" => "approved", "repo" => "resher"})

    html = conn |> get(~p"/") |> html_response(200)

    assert text(html, ~s(#machine-dev1 [data-actor="loop:resher"] [data-quiet])) ==
             "no events yet"
  end

  test "an orchestrator's lanes show under its group with the gate running in each {#monitoring-console/FR-001/S6}",
       %{
         conn: conn
       } do
    mac = source("mac-lanes", :workstation, "max", 10)
    load(mac)
    state(mac, "gate.median/mac-lanes/precommit", %{"seconds" => 600, "recent" => [600]})

    lane = fn name, value ->
      state(
        mac,
        "lane.run/mac-lanes/lagrange/lane/#{name}",
        Map.merge(%{"status" => "running", "repo" => "lagrange", "lane" => "lane/#{name}"}, value)
      )
    end

    lane.("gating", %{"gate" => "precommit", "since" => ago(60)})
    lane.("coding", %{"gate" => nil, "last" => "precommit passed", "since" => ago(300)})
    lane.("stale", %{"gate" => nil, "last" => "precommit passed", "since" => ago(3 * 3600)})

    html = conn |> get(~p"/") |> html_response(200)
    group = ~s(#machine-mac-lanes [data-actor="orchestrator"])

    assert text(html, "#{group} .ac") == "1 task · 1 check · slots 2/2"
    gating = ~s(#{group} [data-run="mac-lanes/lagrange/lane/gating"])
    assert text(html, gating) =~ "lane/gating · precommit"
    assert count(html, "#{gating} [data-ends]") == 1

    assert text(html, ~s(#{group} [data-run="mac-lanes/lagrange/lane/coding"])) =~
             "lane/coding · precommit passed"

    assert count(html, ~s([data-run="mac-lanes/lagrange/lane/stale"])) == 0
  end

  defp ms(at), do: DateTime.to_unix(at, :millisecond)

  defp bands(html) do
    [plot] =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("#m-memory")
      |> LazyHTML.attribute("data-plot")

    JSON.decode!(plot)["bands"]
  end

  @tag scenario: "monitoring-console/FR-013/S1"
  test "a raised alarm is marked and its span shaded", %{conn: conn} do
    dev1 = source("dev1") |> received()
    mac1 = source("mac1") |> received()
    load(dev1)
    load(mac1)
    now = DateTime.truncate(DateTime.utc_now(), :second)

    for minute <- 1..60 do
      raised = if minute in 30..50 or minute <= 2, do: 1, else: 0
      metrics(dev1, DateTime.add(now, -minute * 60), [{"system.memory.alarm", raised, %{}}])
    end

    conn = Plug.Test.init_test_session(conn, %{"range" => "1h"})
    html = conn |> get(~p"/machines/dev1") |> html_response(200)

    assert count(html, ~s(nav.tabs a[href="/machines/dev1"] [data-alarm])) == 1
    assert count(html, ~s(nav.tabs a[href="/machines/mac1"] [data-alarm])) == 0
    assert text(html, "#facts [data-fact=alarm]") =~ "raised"

    assert [[from, to], [again, until]] = bands(html)
    assert from == ms(DateTime.add(now, -50 * 60))
    assert to == ms(DateTime.add(now, -29 * 60))
    assert again == ms(DateTime.add(now, -2 * 60))
    assert until >= ms(now)

    mac = conn |> get(~p"/machines/mac1") |> html_response(200)
    assert text(mac, "#facts [data-fact=alarm]") =~ "not collected"
    assert bands(mac) == []

    overview = conn |> get(~p"/") |> html_response(200)
    assert count(overview, "#machine-dev1 [data-alarm]") == 1
    assert count(overview, "#machine-mac1 [data-alarm]") == 0
  end

  @tag scenario: "monitoring-console/FR-013/S1"
  test "a span raised inside an hour point is shaded from its max" do
    now = ~U[2026-12-03 12:00:00Z]

    points = [
      %{at: ~U[2026-12-03 10:00:00Z], value: 0.0, max: 0.0, tags: %{}},
      %{at: ~U[2026-12-03 11:00:00Z], value: 0.33, max: 1.0, tags: %{}}
    ]

    assert LagrangeConsole.Figures.raised_spans(points, now) == [
             [ms(points |> List.last() |> Map.fetch!(:at)), ms(now)]
           ]
  end
end
