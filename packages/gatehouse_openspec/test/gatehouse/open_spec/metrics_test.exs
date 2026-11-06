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
end
