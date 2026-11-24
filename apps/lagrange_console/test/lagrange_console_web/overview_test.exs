# protects: monitoring-console/FR-008 the Overview shows what runs now, when it ends, and what lands
defmodule LagrangeConsoleWeb.OverviewTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @tag scenario: "monitoring-console/FR-008/S1"
  test "a running prepush shows when main moves", %{conn: conn} do
    dev1 = source("dev1") |> received()
    state(dev1, "seat.median/prepush", %{"status" => "known", "seconds" => 31 * 60})

    state(dev1, "land.entry/lagrange/land/1118c", %{
      "status" => "landing",
      "position" => 1,
      "change" => "c1",
      "step" => "prepush",
      "step_at" => ago(600)
    })

    for {branch, position} <- [{"lane/a", 2}, {"lane/b", 3}] do
      state(dev1, "land.entry/lagrange/#{branch}", %{
        "status" => "queued",
        "position" => position,
        "change" => branch,
        "step" => nil,
        "step_at" => nil
      })
    end

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    queue = ~s(#landing [data-repo="lagrange"])
    assert text(html, "#{queue} [data-landing]") == "land/1118c"
    assert text(html, "#{queue} [data-step]") == "at prepush"
    assert text(html, "#{queue} [data-step-end]") == "ends in 21 min"
    assert text(html, "#{queue} [data-collecting]") == "2 collecting for the next batch"
  end

  @tag scenario: "monitoring-console/FR-008/S2"
  test "a kind with no history shows no expected end", %{conn: conn} do
    dev1 = source("dev1") |> received()
    since = DateTime.add(DateTime.utc_now(), -900)

    state(dev1, "loop.task_run/t1", %{
      "status" => "running",
      "repo" => "lagrange",
      "change" => "c1",
      "task" => "1.1",
      "since" => DateTime.to_iso8601(since)
    })

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    lane = text(html, ~s(#timeline [data-run="t1"] .ln))
    assert lane =~ "started #{Calendar.strftime(since, "%H:%M")}"
    assert lane =~ "no expected end"
    assert count(html, ~s(#timeline [data-run="t1"] b.eta)) == 0
    assert text(html, ~s(#machine-dev1 [data-run="t1"] .left)) == "no expected end"
  end

  test "a reported run reaches an open Overview", %{conn: conn} do
    dev1 = source("dev1") |> received()
    {:ok, view, _html} = conn |> operator_conn() |> live(~p"/")
    refute has_element?(view, ~s([data-run="t9"]))

    state(dev1, "loop.task_run/t9", %{
      "status" => "running",
      "repo" => "lagrange",
      "change" => "c9",
      "task" => "1.1",
      "since" => ago(60)
    })

    send(view.pid, :reload)
    assert has_element?(view, ~s(#machine-dev1 [data-run="t9"]))
  end

  @tag scenario: "monitoring-console/FR-021/S1"
  test "Deploys shows the last deploy per target", %{conn: conn} do
    yesterday = DateTime.add(DateTime.utc_now(), -86_400)
    hour_ago = DateTime.add(DateTime.utc_now(), -3600)
    mac = source("mac") |> received()
    ws = source("ws") |> received()

    deploy(mac, "staging", %{"status" => "ok", "sha" => "aaa111"}, yesterday)
    deploy(ws, "staging", %{"status" => "running", "sha" => "bbb222"}, DateTime.utc_now())
    deploy(mac, "prod", %{"status" => "failed", "sha" => "ccc333"}, hour_ago)

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    assert text(html, ~s(#deploys [data-target="staging"] [data-status])) == "running"
    assert text(html, ~s(#deploys [data-target="staging"] [data-sha])) == "bbb222"
    assert text(html, ~s(#deploys [data-target="prod"] [data-status])) == "failed"
    assert text(html, ~s(#deploys [data-target="prod"] [data-age])) == "1 h ago"
    assert count(html, "#deploys .miss") == 0
  end

  @tag scenario: "monitoring-console/FR-021/S2"
  test "Deploys says no deploy was reported", %{conn: conn} do
    source("mac") |> received()
    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    assert text(html, "#deploys .pb") =~ "No deploy reported in 30 days"
    assert text(html, "#deploys .pb") =~ "mix host.deploy"
    assert count(html, "#deploys .miss") == 0
  end

  @tag scenario: "monitoring-console/FR-022/S1"
  test "Cheap checks lists the landing entry's steps with their times", %{conn: conn} do
    dev1 = source("dev1") |> received()
    t0 = DateTime.add(DateTime.utc_now(), -600)
    key = "land.entry/lagrange/land/x"
    entry = %{"position" => 1, "change" => "c1", "branch" => "land/x"}

    for {step, offset} <- [{"rebase", 0}, {"compile", 120}, {"proof", 300}] do
      at = DateTime.add(t0, offset)
      value = Map.merge(entry, %{"status" => "landing", "step" => step})
      state(dev1, key, Map.put(value, "step_at", DateTime.to_iso8601(at)), at)
    end

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)
    checks = ~s(#landing [data-repo="lagrange"] [data-checks])

    assert text(html, ~s(#{checks} [data-check="rebase"] [data-time])) == "2 min"
    assert text(html, ~s(#{checks} [data-check="compile"] [data-time])) == "3 min"
    assert text(html, ~s(#{checks} [data-current])) =~ "proof"
    assert count(html, ~s(#landing .miss)) == 0
  end

  @tag scenario: "monitoring-console/FR-022/S2"
  test "Recent shows each landing's outcome", %{conn: conn} do
    dev1 = source("dev1") |> received()
    t0 = DateTime.add(DateTime.utc_now(), -3600)
    queued = %{"status" => "queued", "position" => 1, "change" => "c1"}

    for {branch, closing, offset} <- [
          {"land/a", %{"status" => "landed", "branch" => "land/a"}, 600},
          {"land/b",
           %{
             "status" => "waiting",
             "branch" => "land/b",
             "step" => "proof",
             "finding" => "2_tests_failed"
           }, 1200}
        ] do
      state(dev1, "land.entry/lagrange/#{branch}", queued, t0)
      state(dev1, "land.entry/lagrange/#{branch}", closing, DateTime.add(t0, offset))
    end

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)
    recent = ~s(#landing [data-repo="lagrange"] [data-recent])

    assert [
             {"land/b", "waiting"},
             {"land/a", "landed"}
           ] =
             html
             |> LazyHTML.from_document()
             |> LazyHTML.query("#{recent} li")
             |> Enum.map(
               &{LazyHTML.attribute(&1, "data-branch") |> hd(),
                LazyHTML.attribute(&1, "data-outcome") |> hd()}
             )

    assert text(html, ~s(#{recent} [data-branch="land/b"])) =~ "proof"
    assert text(html, ~s(#{recent} [data-branch="land/b"])) =~ "2_tests_failed"
    refute text(html, ~s(#{recent} [data-branch="land/b"])) =~ "landed"
  end

  test "empty land columns say what they wait for", %{conn: conn} do
    dev1 = source("dev1") |> received()
    state(dev1, "land.entry/lagrange/land/q", %{"status" => "queued", "position" => 1})

    html = conn |> operator_conn() |> get(~p"/") |> html_response(200)

    assert text(html, ~s(#landing [data-checks])) =~ "No entry is landing"

    assert text(html, ~s(#landing [data-recent])) =~
             "No entry left the queue in the last 24 hours"

    assert count(html, ~s(#landing .miss)) == 0
  end

  defp deploy(source, target, value, at) do
    since = at |> DateTime.add(-60) |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    state(
      source,
      "deploy.run/#{source.name}/#{target}",
      Map.merge(%{"target" => target, "repo" => "lagrange", "since" => since}, value),
      at
    )
  end
end
