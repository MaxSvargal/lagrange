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

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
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
      rewrites: [],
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

  defp usage(usd, extra),
    do: ev("agent_usage", %{"usd" => usd, "output" => 10}, Map.merge(%{"change" => "c"}, extra))

  defp landed(opts \\ []) do
    t1 = merge("t1", 10, "lane/a", ticks: [{"c", "1.1"}])
    t2 = merge("t2", 11, "lane/b", ticks: [{"c", "1.2"}])
    revert = commit("r", 11, reverts: "t2") |> Map.put(:at, ~U[2026-11-05 11:00:00Z])
    if opts[:reverted], do: [t1, t2, revert], else: [t1, t2]
  end

  @two [{2, "1.1"}, {3, "1.2"}]

  defp cost(history, events, changes \\ %{}),
    do: Metrics.week(%{history: history, events: events, changes: changes}, @day).cost

  @tag subject: "verification/FR-1132/S1"
  test "a reverted task is spend without acceptance" do
    events = for {usd, task} <- @two, do: usage(usd, %{"task" => task})
    cost = cost(landed(reverted: true), events)

    assert {cost.landed, cost.accepted} == {2, 1}
    assert Metrics.Cost.money(cost.per_task) == "5.00"
  end

  @tag subject: "verification/FR-1132/S2"
  test "subagents count, the orchestrator is overhead" do
    events =
      for({usd, task} <- @two, do: usage(usd, %{"task" => task})) ++
        [usage(1, %{}), usage(4, %{"change" => nil, "actor" => "orchestrator"})]

    cost = cost(landed(), events)

    assert Metrics.Cost.text(cost.changes["c"]) == "6.00"
    assert Metrics.Cost.text(cost.overhead) == "4.00"
    assert Metrics.Cost.money(cost.per_task) == "5.00"
  end

  @tag subject: "verification/FR-1132/S3"
  test "critical work waits for the person" do
    critical = %{"c" => %{blast_radius: "critical", classes: %{}}}
    waiting = [merge("t1", 10, "lane/a", ticks: [{"c", "1.1"}])]
    accepted = [merge("t1", 10, "lane/a", ticks: [{"c", "1.1"}], accepted: true)]

    assert %{landed: 1, accepted: 0} = cost(waiting, [], critical)
    assert %{landed: 1, accepted: 1} = cost(accepted, [], critical)
  end

  @tag subject: "verification/FR-1132/S4"
  test "unpriced usage is a lower bound" do
    events =
      for({usd, task} <- @two, do: usage(usd, %{"task" => task})) ++
        [usage(nil, %{"task" => "1.1"})]

    assert Metrics.Cost.text(cost(landed(), events).tasks["c/1.1"]) == ">= 2.00 (1 unpriced)"
  end

  defp week(events), do: Metrics.week(%{events: events}, @day)

  defp wait(on, seconds), do: ev("wait", %{"on" => on, "ms" => seconds * 1000}, %{})

  @tag subject: "verification/FR-1133/S1"
  test "waits by kind and open person items" do
    opened = %{"at" => "2026-10-31T00:00:00Z"}

    figures =
      week(
        for(s <- [0, 0, 10, 50], do: wait("heavy_run", s)) ++
          [
            wait("person", 420),
            ev(
              "person_item",
              %{"item" => "p1", "type" => "question", "state" => "opened"},
              opened
            ),
            ev(
              "person_item",
              %{"item" => "p2", "type" => "question", "state" => "opened"},
              opened
            ),
            ev("person_item", %{"item" => "p2", "type" => "question", "state" => "closed"}, %{})
          ]
      )

    assert %{count: 4, median_s: 5.0} = figures.waits["heavy_run"]
    assert %{count: 1} = figures.waits["person"]
    assert figures.person_items == %{open: 1, oldest_days: 3}
  end

  @tag subject: "verification/FR-1133/S2"
  test "reliability per lane counts questions under a never-ask brief" do
    lane = %{"lane" => "lane/x"}

    figures =
      week([
        ev("agent_reliability", %{"agent" => "a", "seen" => 1, "resumes" => 0}, lane),
        ev(
          "agent_reliability",
          %{
            "agent" => "a",
            "seen" => 2,
            "handback_failed" => true,
            "resumes" => 2,
            "questions" => 1,
            "never_ask" => true
          },
          lane
        ),
        ev("agent_reliability", %{"agent" => "b", "questions" => 1, "never_ask" => false}, lane)
      ])

    assert %{agents: 2, handback_failed: 1, resumes: 2, never_ask_questions: 1} =
             figures.reliability.lanes["lane/x"]

    assert %{agents: 2} = figures.reliability.actors["subagent"]
  end

  @tag subject: "verification/FR-1133/S3"
  test "review confirmed share and misses" do
    finding = fn id, lane, blocking ->
      ev("review_finding", %{"finding" => id, "blocking" => blocking}, %{"lane" => lane})
    end

    disposed =
      for {id, d} <- [f1: "confirmed", f2: "confirmed", f3: "confirmed", f4: "dismissed"] do
        [
          finding.("#{id}", "lane/q", true),
          ev("review_disposition", %{"finding" => "#{id}", "disposition" => d}, %{})
        ]
      end

    missed = [
      finding.("f5", "lane/r", false),
      ev("gate_run", %{"gate" => "precommit", "status" => "failed"}, %{
        "lane" => "lane/r",
        "at" => "2026-11-02T11:00:00Z"
      })
    ]

    review = week(List.flatten(disposed) ++ missed).review

    assert review.share == 0.75
    assert review.misses == 1
  end

  defp run(lane, minute, data, steps \\ []) do
    at = "2026-11-02T10:#{String.pad_leading("#{minute}", 2, "0")}:00Z"
    data = Map.merge(%{"gate" => "prepush", "status" => "failed", "failed" => ["test"]}, data)

    for(
      {step, status, tree} <- steps,
      do:
        ev(
          "gate_step",
          %{"gate" => "prepush", "step" => step, "status" => status, "tree" => tree},
          %{
            "lane" => lane,
            "at" => at
          }
        )
    ) ++ [ev("gate_run", data, %{"lane" => lane, "at" => at})]
  end

  defp flake(lane, minute) do
    ev("step_flake", %{"gate" => "prepush", "step" => "test"}, %{
      "lane" => lane,
      "at" => "2026-11-02T10:#{minute}:00Z"
    })
  end

  @tag subject: "verification/FR-1351/S1"
  test "a red on a known-green tree with a new toolchain is drift" do
    green =
      run("l", 0, %{"status" => "passed", "failed" => [], "env" => "e1"}, [{"test", "ok", "t"}])

    red = run("l", 5, %{"env" => "e2"}, [{"test", "failed", "t"}])
    same = run("m", 6, %{"env" => "e1"}, [{"test", "failed", "t"}])
    flaky = run("f", 7, %{"env" => "e3"}, [{"test", "failed", "t"}]) ++ [flake("f", 8)]

    reds = week(green ++ red ++ same ++ flaky).reds

    assert reds.causes == %{"drift" => 1, "defect" => 1, "flaky" => 1}
  end

  @tag subject: "verification/FR-1351/S2"
  test "a red that passes on rerun is a false red" do
    events =
      Enum.flat_map(1..6, &run("d#{&1}", &1, %{})) ++
        Enum.flat_map(1..3, &(run("f#{&1}", 10 + &1, %{}) ++ [flake("f#{&1}", 20 + &1)])) ++
        run("o", 30, %{"class" => "load"})

    reds = week(events).reds

    assert reds.causes == %{"defect" => 6, "flaky" => 3, "overload" => 1}
    assert {reds.false_reds, reds.total} == {4, 10}
    assert reds.false_share == 0.4
  end

  @tag subject: "verification/FR-1352/S1"
  test "lane setup totals by median and 90th percentile" do
    events = for s <- [10, 20, 30, 40, 100], do: ev("lane_setup", %{"total_s" => s}, %{})

    assert week(events).lane_setup == %{count: 5, median_s: 30.0, p90_s: 76.0}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1353/S1"
  test "a ticked task is not a rewrite", %{tmp_dir: root} do
    repo!(root, "2026-11-02T08:00:00Z")
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [ ] 1.1 One\n- [ ] 1.2 Two\n")
    commit!(root, "Draft c", "2026-11-02T08:30:00Z")
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [x] 1.1 One\n- [ ] 1.2 Two\n")
    commit!(root, "Tick 1.1", "2026-11-02T09:30:00Z")

    put(
      root,
      "openspec/changes/c/tasks.md",
      "## 1. Work\n\n- [x] 1.1 One\n- [ ] 1.2 Two, then three\n"
    )

    commit!(root, "Rewrite 1.2", "2026-11-02T10:30:00Z")

    {:ok, history} = History.read(root, "main")
    started = ev("lane_started", %{}, %{"change" => "c", "at" => "2026-11-02T09:00:00Z"})

    assert Metrics.week(%{history: history, events: [started]}, @day).rewrites == %{"c" => 1}
  end

  @tag subject: "verification/FR-1354/S1"
  test "two models share one landed task" do
    history =
      for {task, hour} <- [{"1.1", 10}, {"1.2", 11}, {"1.3", 12}, {"1.4", 13}],
          do: merge("t#{task}", hour, "lane/#{task}", ticks: [{"c", task}])

    events =
      for {model, tokens} <- [{"opus-5", 400_000}, {"sonnet-5", 100_000}],
          do: usage(1, %{"model" => model, "task" => "1.1"}) |> put_in(["data", "output"], tokens)

    models = Metrics.week(%{history: history, events: events}, @day).models

    assert %{tokens: 400_000, per_task: 100_000.0} = models["opus-5"]
    assert %{tokens: 100_000, per_task: 25_000.0} = models["sonnet-5"]
  end

  @tag subject: "verification/FR-1354/S2"
  test "landed tasks come from task_landed events without git history" do
    landed =
      for {task, hour} <- [{"1.1", 10}, {"1.2", 11}, {"1.3", 12}] do
        data = %{
          "repo" => "r",
          "change" => "c",
          "task" => task,
          "commit" => "m#{task}",
          "approved_at" => "2026-11-02T08:00:00Z"
        }

        ev("task_landed", data, %{
          "change" => "c",
          "task" => task,
          "at" => "2026-11-02T#{hour}:00:00Z"
        })
      end

    usage =
      usage(1, %{"model" => "opus-5", "task" => "1.1"}) |> put_in(["data", "output"], 300_000)

    week = Metrics.week(%{events: [usage | landed]}, @day)

    assert week.cost.landed == 3
    assert week.landings == 3
    assert %{lead_min: 240} = week.changes["c"]
    assert %{tokens: 300_000, per_task: 100_000.0} = week.models["opus-5"]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1354/S2"
  test "a landing records one task_landed per task it lands", %{tmp_dir: root} do
    repo!(root, "2026-11-02T08:00:00Z")
    put(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [ ] 1.1 One\n- [ ] 1.2 Two\n")
    commit!(root, "Approve c", "2026-11-02T09:00:00Z")
    {old, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)

    merge =
      land!(root, "lane/c", "2026-11-02T09:30:00Z", "2026-11-02T11:00:00Z", %{
        "openspec/changes/c/tasks.md" => "## 1. Work\n\n- [x] 1.1 One\n- [x] 1.2 Two\n"
      })

    assert :ok = Metrics.Landed.record(root, String.trim(old), merge)

    events =
      for e <- Gatehouse.Events.read(root, with_test: true, kind: "task_landed"),
          do: e |> Map.delete("test") |> Map.put("at", "2026-11-02T11:00:00Z")

    assert Enum.sort(Enum.map(events, &{&1["change"], &1["task"], &1["data"]["commit"]})) ==
             [{"c", "1.1", merge}, {"c", "1.2", merge}]

    week = Metrics.week(%{events: events}, @day)
    assert {week.cost.landed, week.changes["c"].lead_min} == {2, 120}
  end
end
