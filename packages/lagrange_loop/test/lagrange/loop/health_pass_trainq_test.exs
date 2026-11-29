defmodule Lagrange.Loop.HealthPassTrainqTest do
  # protects: coding-loop/FR-1671 the health pass finds a train queue unit that
  # is not active, queued entries that wait with no train over 30 minutes, and a
  # RED or HOTFIX-RED line over 60 minutes old that no later line follows up.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.HealthPass.Trainq

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @now ~U[2026-11-28 12:00:00Z]

  defp ago(minutes), do: @now |> DateTime.add(-minutes * 60) |> DateTime.to_iso8601()
  defp epoch(minutes), do: DateTime.to_unix(@now) - minutes * 60

  defp write!(dir, opts) do
    repos =
      Keyword.get(opts, :repos, [
        "repo lagrange queued=0 oldest=- flight=none next=none half=none culprit=0 paused=0"
      ])

    text =
      Enum.join(
        ["state /home/q/orch/trainq", "unit lagrange-trainq.service #{opts[:active] || "active"}"] ++
          repos ++ ["events"] ++ Keyword.get(opts, :events, []),
        "\n"
      ) <> "\n"

    File.write!(Path.join(dir, "trainq.txt"), text)
    dir
  end

  defp keys(dir), do: dir |> find() |> Enum.map(& &1.key)
  defp find(dir), do: Trainq.findings(dir, @now, HealthPass.limits())

  @tag scenario: "coding-loop/FR-1671/S1"
  test "a queue unit that is not active is a finding; an active one is not", %{tmp_dir: dir} do
    assert [f] = dir |> write!(active: "inactive") |> find()
    assert f.key == "trainq:unit"
    assert f.cause =~ "lagrange-trainq.service is inactive"
    assert keys(write!(dir, [])) == []
    assert Trainq.findings(Path.join(dir, "none"), @now, HealthPass.limits()) == []
    assert Trainq.findings(nil, @now, HealthPass.limits()) == []
  end

  @tag scenario: "coding-loop/FR-1671/S2"
  test "entries queued over 30 minutes with no train are a finding per repository", %{
    tmp_dir: dir
  } do
    repos = [
      "repo lagrange queued=2 oldest=#{epoch(40)} flight=none next=none half=none culprit=0 paused=0",
      "repo resher queued=1 oldest=#{epoch(50)} flight=rstrain9-1128 next=none half=none culprit=0 paused=0"
    ]

    assert [f] = dir |> write!(repos: repos) |> find()
    assert f.key == "trainq:idle:lagrange"
    assert f.cause =~ "2 entries of lagrange queued, the oldest for 40 min"

    young = [
      "repo lagrange queued=2 oldest=#{epoch(20)} flight=none next=none half=none culprit=0 paused=0"
    ]

    assert keys(write!(dir, repos: young)) == []

    searching = [
      "repo lagrange queued=2 oldest=#{epoch(40)} flight=none next=none half=none culprit=1 paused=0"
    ]

    assert keys(write!(dir, repos: searching)) == []

    paused = [
      "repo resher queued=1 oldest=#{epoch(90)} flight=none next=none half=none culprit=0 paused=1"
    ]

    assert [p] = dir |> write!(repos: paused) |> find()
    assert p.key == "trainq:idle:resher"
    assert p.cause =~ "(paused)"
    assert p.act =~ "/home/q/orch/trainq/resher/pause"
  end

  @tag scenario: "coding-loop/FR-1671/S3"
  test "a RED whose held branch no later line names, and a HOTFIX-RED with no later proof, are findings",
       %{tmp_dir: dir} do
    events = [
      "#{ago(90)} RED train154-1128: lane-gate: run 1 of lagrange, gate prepush, exit 1  class=real",
      "#{ago(90)} HELD-RED train154-1128 20261128T171115-lane_x lane/x 7c467217d829 alone=1 log /l",
      "#{ago(80)} QUEUED lane/y approve=[] rehearse=[]",
      "#{ago(75)} HOTFIX-RED hf1: the full prepush of the new main is red (exit 1), fix-forward item /i",
      "#{ago(70)} resher: QUEUED lane/x approve=[] rehearse=[]"
    ]

    assert [red, hot] = dir |> write!(events: events) |> find()
    assert red.key == "trainq:red:lagrange:train154-1128"
    assert red.cause =~ "RED train154-1128 of lagrange 90 min ago"
    assert red.evidence =~ "class=real"
    assert hot.key == "trainq:red:lagrange:hf1"
    assert hot.act =~ "/home/q/orch/trainq/fixforward/hf1.item"
  end

  @tag scenario: "coding-loop/FR-1671/S4"
  test "a followed-up, young or old red is no finding", %{tmp_dir: dir} do
    events = [
      "#{ago(200)} RED train1-1128: exit 1 class=real",
      "#{ago(200)} HELD-RED train1-1128 e1 lane/a 111 alone=1 log /l",
      "#{ago(150)} QUEUED lane/a approve=[] rehearse=[]",
      "#{ago(190)} RED train2-1128: exit 1 class=real",
      "#{ago(190)} BISECT train2-1128 lanes=2: train2-1128-a=[e2 ] train2-1128-b=[e3 ]",
      "#{ago(180)} HOTFIX-RED hf2: red",
      "#{ago(170)} HOTFIX-GREEN hf3 abc: the full prepush of the new main passed",
      "#{ago(30)} RED train3-1128: exit 1 class=real",
      "#{ago(30)} HELD-RED train3-1128 e4 lane/c 222 alone=1 log /l",
      "#{ago(2000)} RED train0-1126: exit 1 class=real"
    ]

    assert keys(write!(dir, events: events)) == []
  end
end
