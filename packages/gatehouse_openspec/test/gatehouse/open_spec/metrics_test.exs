defmodule Gatehouse.OpenSpec.MetricsTest do
  # protects: the weekly figures count attempts, lead times, rework, escaped defects, cost per accepted task, waits, reliability and review quality by their definitions (verification/FR-1130 to FR-1133)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.HistoryFixture
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3]

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.History

  @day %{from: ~U[2026-11-02 00:00:00Z], to: ~U[2026-11-03 00:00:00Z]}

  defp ev(kind, data, extra) do
    Map.merge(
      %{
        "v" => 1,
        "id" => "e#{System.unique_integer([:positive])}",
        "at" => "2026-11-02T10:00:00Z",
        "lane" => "main",
        "change" => nil,
        "task" => nil,
        "actor" => "subagent",
        "ctx" => "env",
        "kind" => kind,
        "data" => data
      },
      extra
    )
  end

  defp gate_runs(statuses) do
    for {status, i} <- Enum.with_index(statuses) do
      failed = if status == "failed", do: ["test"], else: []

      ev("gate_run", %{"gate" => "precommit", "status" => status, "failed" => failed}, %{
        "lane" => "lane/x",
        "sha" => "h#{i}",
        "at" => "2026-11-02T10:0#{i}:00Z"
      })
    end
  end

  @s1 ~w(failed passed passed failed failed passed)

  @tag subject: "verification/FR-1130/S1"
  test "attempts, not heads" do
    report = Metrics.week(%{events: gate_runs(@s1)}, @day)

    assert report.lanes["lane/x"].first_pass == %{total: 3, first: 1, adjusted: 1}
  end

  @tag subject: "verification/FR-1130/S2"
  test "a flake does not count against the first pass" do
    [first | rest] = gate_runs(@s1)

    flake =
      ev("step_flake", %{"gate" => "precommit", "step" => "test"}, %{
        "lane" => "lane/x",
        "at" => "2026-11-02T10:01:00Z"
      })

    report = Metrics.week(%{events: [first, flake | rest]}, @day)

    assert report.lanes["lane/x"].first_pass == %{total: 3, first: 1, adjusted: 2}
  end

  @tag :tmp_dir
  @tag subject: "verification/FR-1130/S3"
  test "lead time and rework", %{tmp_dir: root} do
    repo!(root, "2026-11-02T08:00:00Z")
    put(root, "openspec/changes/c/.openspec.yaml", "status: draft\n")
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [ ] 1.1 One\n")
    commit!(root, "Draft c", "2026-11-02T08:30:00Z")
    put(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    commit!(root, "Approve c", "2026-11-02T09:00:00Z")

    merge =
      land!(root, "lane/c", "2026-11-02T09:30:00Z", "2026-11-02T11:00:00Z", %{
        "openspec/changes/c/tasks.md" => "## 1. Work\n\n- [x] 1.1 One\n",
        "openspec/changes/c/scr/SCR-001.md" => "# SCR-001\n"
      })

    revert!(root, merge, "2026-11-02T12:00:00Z")

    {:ok, history} = History.read(root, "main")
    report = Metrics.week(%{history: history}, @day)

    assert report.lanes["lane/c"].lead_min == 90
    assert report.changes["c"].lead_min == 120
    assert %{reverts: 1, scr: 1} = report.changes["c"].rework
  end

  defp commit(sha, hour, opts \\ []) do
    %{
      sha: sha,
      at: DateTime.new!(~D[2026-11-02], Time.new!(hour, 0, 0)),
      parents: Keyword.get(opts, :parents, ["p"]),
      subject: Keyword.get(opts, :subject, "Work"),
      lane: opts[:lane],
      first_at: nil,
      reverts: opts[:reverts],
      ticks: Keyword.get(opts, :ticks, []),
      scr: [],
      approved: [],
      accepted: Keyword.get(opts, :accepted, false)
    }
  end

  defp merge(sha, hour, lane, opts \\ []),
    do: commit(sha, hour, [parents: ["p", "s"], lane: lane, subject: "Merge #{lane}: x"] ++ opts)

  defp step(sha, status, extra \\ %{}) do
    ev(
      "gate_step",
      Map.merge(%{"gate" => "prepush", "step" => "test", "status" => status}, extra),
      %{
        "sha" => sha
      }
    )
  end

  defp defects(history, events),
    do: Metrics.week(%{history: history, events: events}, @day).defects

  @tag subject: "verification/FR-1131/S1"
  test "one landing between green and red" do
    history = [commit("a", 9), merge("m", 10, "lane/x"), commit("b", 11)]

    assert %{total: 1, attributed: [%{landing: "m", lane: "lane/x"}], ambiguous: []} =
             defects(history, [step("a", "ok"), step("b", "failed")])
  end

  @tag subject: "verification/FR-1131/S2"
  test "two landings make it ambiguous" do
    history = [
      commit("a", 9),
      merge("mx", 10, "lane/x"),
      merge("my", 11, "lane/y"),
      commit("b", 12)
    ]

    assert %{total: 1, attributed: [], ambiguous: [defect]} =
             defects(history, [step("a", "ok"), step("b", "failed")])

    assert Enum.map(defect.candidates, & &1.lane) == ["lane/x", "lane/y"]
  end

  @tag subject: "verification/FR-1131/S3"
  test "flakes and environments are not defects; a revert is" do
    history = [commit("a", 9), merge("m", 10, "lane/x"), commit("b", 11)]
    flake = ev("step_flake", %{"gate" => "prepush", "step" => "test"}, %{})

    assert %{total: 0} = defects(history, [step("a", "ok"), step("b", "failed"), flake])

    assert %{total: 0} =
             defects(history, [
               step("a", "ok"),
               step("b", "failed", %{"outcome" => "environment"})
             ])

    reverted = [commit("a", 9), merge("m", 10, "lane/x"), commit("r", 11, reverts: "m")]

    assert %{total: 1, attributed: [%{kind: "revert", landing: "m", lane: "lane/x"}]} =
             defects(reverted, [])
  end
end
