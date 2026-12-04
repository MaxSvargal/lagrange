defmodule Lagrange.Loop.OrchestratorWindowTest do
  # protects: coding-loop/FR-753 windows sized by context tokens;
  # coding-loop/FR-754 a window's review from the store;
  # coding-loop/FR-757 throughput beside its costs, and objectives.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO
  require Ash.Query

  alias Lagrange.Loop.{Config, Orchestrator}
  alias Lagrange.Loop.Store.{Event, Item}

  defp fixture(dir, config \\ "[]") do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  setup do
    LagrangeTestKit.Env.with_env(%{
      "LAGRANGE_PERSON" => "ann",
      "GATEHOUSE_ACTOR" => nil,
      "LAGRANGE_SESSION_ID" => "s-ann"
    })

    :ok
  end

  defp seed!(root, kind, data, at, change \\ "c") do
    Ash.Seed.seed!(Event, %{
      repo_root: root,
      change: change,
      kind: kind,
      data: data,
      inserted_at: at
    })
  end

  # A window of ann's opened an hour ago, at 30000 tokens.
  defp opened!(root, number \\ 1) do
    t = DateTime.add(DateTime.utc_now(), -3600, :second)

    seed!(
      root,
      "window_opened",
      %{"person" => "ann", "number" => number, "tokens" => 30_000},
      t,
      nil
    )

    t
  end

  defp windows(kind),
    do: Event |> Ash.Query.filter(kind == ^kind) |> Ash.Query.sort(seq: :asc) |> Ash.read!()

  @tag scenario: "coding-loop/FR-753/S1"
  test "context growth decides", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [window: [tokens: 200000]]]")

    assert loop!(root, ["window", "--check"]) =~ ~r/^due: window: no open window$/m
    assert loop!(root, ["window", "open", "--context-tokens", "30000"]) =~ "window 1 open since"

    assert [
             %{
               data: %{"person" => "ann", "number" => 1, "tokens" => 30_000, "session" => "s-ann"}
             }
           ] =
             windows("window_opened")

    assert File.read!(Path.join(root, ".git/gatehouse/orchestrator-client-s-ann.window")) ==
             "1 30000\n"

    assert loop!(root, ["window", "--check", "--context-tokens", "229999"]) =~
             ~r/^due: none \(window 1, context grew 199999 tokens of 200000\)$/m

    assert loop!(root, ["window", "--check", "--context-tokens", "230000"]) =~
             ~r/^due: window: context grew 200000 tokens of 200000 \(30000 to 230000\)$/m

    off = fixture(Path.join(dir, "off"), "[orchestrator: [window: [tokens: nil]]]")

    assert loop!(off, ["window", "--check", "--context-tokens", "999999"]) =~
             ~r/^due: none \(window off\)$/m

    # The defaults, and settings that are not counts.
    settings = Config.validate([])[:orchestrator]
    assert settings[:window] == [tokens: 200_000]
    assert settings[:runway_hours] == 4
    assert settings[:objectives] == [item_age_minutes: 10, runway_low_minutes: 0]

    assert Config.validate(orchestrator: [runway_hours: nil, objectives: []])[:orchestrator][
             :objectives
           ] == []

    for bad <- [
          [window: [tokens: 0]],
          [runway_hours: "4"],
          [objectives: [age: 1]],
          [objectives: [item_age_minutes: -1]]
        ] do
      assert_raise ArgumentError, ~r/loop: \[orchestrator: /, fn ->
        Config.validate(orchestrator: bad)
      end
    end
  end

  @tag scenario: "coding-loop/FR-753/S2"
  test "a compaction closes the window late", %{dir: dir} do
    root = fixture(dir)
    loop!(root, ["window", "open", "--context-tokens", "30000"])

    assert loop!(root, ["window", "--check", "--compacted", "--context-tokens", "25000"]) =~
             ~r/^due: window: the session reports a compaction since window 1 opened$/m
  end

  @tag scenario: "coding-loop/FR-754/S1"
  test "the review counts what happened in the window", %{dir: dir} do
    root = fixture(dir)
    t = opened!(root)
    seed!(root, "landed", %{"merge" => "m0"}, DateTime.add(t, -60))
    for n <- 1..2, do: seed!(root, "landed", %{"merge" => "m#{n}"}, DateTime.add(t, n * 60))

    for n <- 1..5 do
      seed!(root, "task_started", %{"task" => "1.#{n}"}, DateTime.add(t, n * 60))

      seed!(
        root,
        "closed",
        %{"task" => "1.#{n}", "commit" => "s#{n}"},
        DateTime.add(t, n * 60 + 600)
      )
    end

    for key <- ~w(p1 p2 p3), do: {:ok, _} = Orchestrator.put(root, "plan", key, "land #{key}")
    for key <- ~w(p1 p2), do: {:ok, _} = Orchestrator.done(root, "plan", key, rev: :current)

    out = loop!(root, ["window", "close", "--note", "gate reds held lane x"])

    assert out =~ "window 1 closed: "
    assert out =~ "  landings 2, reverted 0, sent back 0\n"
    assert out =~ "  task commits 5, tasks started 5\n"
    assert out =~ "  plans 2 done of 3\n"
    assert out =~ "  runway at open unknown, task-hours closed 0.8\n"
    assert out =~ "note: gate reds held lane x"
    assert out =~ ~r/^window 2 open since/m

    assert [%{data: closed}] = windows("window_closed")
    assert %{"number" => 1, "note" => "gate reds held lane x", "person" => "ann"} = closed
    assert %{"landings" => 2, "task_commits" => 5} = closed["figures"][root]
    assert [_, %{data: %{"number" => 2}}] = windows("window_opened")

    # A note over 280 characters is refused.
    assert_raise Mix.Error, ~r/--note is 281 characters/, fn ->
      loop!(root, ["window", "close", "--note", String.duplicate("x", 281)])
    end
  end

  @tag scenario: "coding-loop/FR-754/S2"
  test "the brief shows the rhythm", %{dir: dir} do
    root = fixture(dir)
    opened!(root, 4)
    loop!(root, ["window", "close"])

    first = Orchestrator.brief(root).body
    assert first == Orchestrator.brief(root).body
    assert first =~ ~r/^  window 5 open since \S+ at 0 tokens$/m

    assert first =~
             ~r/^  window 4 closed: landings 0, reverted 0, sent back 0, task commits 0, plans 0 done of 0, asleep 0$/m
  end

  @tag scenario: "coding-loop/FR-754/S3"
  test "an agent cannot close a window", %{dir: dir} do
    root = fixture(dir)
    LagrangeTestKit.Env.with_env(%{"GATEHOUSE_ACTOR" => "agent"})

    for command <- ["close", "open"] do
      assert_raise Mix.Error, ~r/GATEHOUSE_ACTOR is agent.*window #{command} is refused/, fn ->
        loop!(root, ["window", command])
      end
    end

    assert windows("window_closed") == []
    assert windows("window_opened") == []
  end

  @tag scenario: "coding-loop/FR-757/S1"
  test "throughput is shown with its costs", %{dir: dir} do
    root = fixture(dir)
    t = opened!(root)
    seed!(root, "task_started", %{"task" => "1.1"}, DateTime.add(t, 60))
    for n <- 1..3, do: seed!(root, "landed", %{"merge" => "m#{n}"}, DateTime.add(t, 60 + n * 600))
    seed!(root, "revert_landed", %{"merge" => "m1"}, DateTime.add(t, 1800))
    seed!(root, "reviewed", %{"verdict" => "send_back"}, DateTime.add(t, 1900))
    seed!(root, "reviewed", %{"verdict" => "pass"}, DateTime.add(t, 2000))
    seed!(root, "task_started", %{"task" => "1.1"}, DateTime.add(t, 120), "open")
    {:ok, _} = Orchestrator.put(root, "lane", "open", "lane of open")

    out = loop!(root, ["window", "close"])

    assert out =~ "  landings 3, reverted 1, sent back 1\n"
    assert out =~ "  open changes 1, busy lanes 1, median change hours 0.3\n"
  end

  @tag scenario: "coding-loop/FR-757/S2"
  test "the last review's drafts are followed up", %{dir: dir} do
    root = fixture(dir)
    opened!(root)

    for id <- ~w(d1 d2) do
      write!(root, "openspec/changes/#{id}/.openspec.yaml", "schema: lagrange\nstatus: draft\n")
    end

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "two drafts"])

    loop!(root, ["window", "close"])
    assert [%{data: %{"drafts" => %{^root => ["d1", "d2"]}}}] = windows("window_closed")

    write!(root, "openspec/changes/d1/.openspec.yaml", "schema: lagrange\nstatus: approved\n")
    git!(root, ["commit", "-q", "-am", "approve d1"])

    assert loop!(root, ["window", "close"]) =~ "  drafts followed up 1 of 2\n"
  end

  @tag scenario: "coding-loop/FR-757/S3"
  test "a missed objective takes the next window", %{dir: dir} do
    root = fixture(dir)
    t = opened!(root)

    Ash.Seed.seed!(Item, %{
      repo_root: root,
      kind: "question",
      addressee: "orchestrator",
      reason: "which lane first?",
      inserted_at: DateTime.add(t, 60),
      decided_at: DateTime.add(t, 60 + 25 * 60),
      decision: "x"
    })

    out = loop!(root, ["window", "close"])

    assert out =~ "  orchestrator items decided 1, median age 25 minutes\n"
    assert out =~ ~r/^objective item_age_minutes: 25 of 10, not met$/m
    assert out =~ ~r/^objective runway_low_minutes: 0 of 0, met$/m
    assert [_, %{data: %{"reliability" => ["item_age_minutes"]}}] = windows("window_opened")

    assert Orchestrator.brief(root).body =~
             ~r/window 2 open since .*, reliability: item_age_minutes$/m
  end

  @tag scenario: "coding-loop/FR-757/S4"
  test "objectives off", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [objectives: []]]")
    t = opened!(root)

    Ash.Seed.seed!(Item, %{
      repo_root: root,
      kind: "question",
      addressee: "orchestrator",
      reason: "which lane first?",
      inserted_at: DateTime.add(t, 60),
      decided_at: DateTime.add(t, 60 + 25 * 60),
      decision: "x"
    })

    refute loop!(root, ["window", "close"]) =~ ~r/^objective/m
    assert [_, %{data: %{"reliability" => []}}] = windows("window_opened")
  end
end
