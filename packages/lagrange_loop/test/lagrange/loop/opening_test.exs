defmodule Lagrange.Loop.OpeningTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{HostProfile, Opening, Orchestrator}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @sections ~w(hosts metrics observations proposals questions unfinished)

  @design """
  # Design

  ## Open Questions

  - Which currency does the shop show
    to a guest?
  - Do refunds keep the coupon?

  ## Risks
  """

  defp draft(created),
    do: %{meta: "status: draft\nstream: coding-loop\ncreated: #{created}\n"}

  defp fixture(dir, changes) do
    changes =
      changes
      |> Map.put("c", %{tasks: tasks(["1.1 One", "1.2 Two"]), meta: "status: in-progress\n"})
      |> Map.put("shop", %{tasks: tasks(["1.1 One"]), meta: "status: approved\n", design: @design})

    root = repo!(dir, changes)

    for {name, %{meta: "status: draft" <> _}} <- changes,
        do:
          File.write!(
            Path.join([root, "openspec/changes", name, "proposal.md"]),
            "# #{name}\n\nEvidence: lessons.tsv row 3\n"
          )

    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "plan"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "plan/c/x"},
        action: :start
      )

    Ash.update!(run, %{ask: "which theme does the shop use?"}, action: :park)

    verdicts = Path.join(dir, "verdicts.jsonl")

    File.write!(
      verdicts,
      JSON.encode!(%{"id" => "v-1", "verdict" => "red", "change" => "c"}) <> "\n"
    )

    {:ok, profile} = HostProfile.load(root, %{"HOME" => dir})
    {root, profile, verdicts}
  end

  defp opts(dir, verdicts),
    do: [
      verdicts: verdicts,
      friction: fn -> "" end,
      env: %{"XDG_CONFIG_HOME" => Path.join(dir, "config")},
      base: "main"
    ]

  defp section(sections, name), do: Enum.find(sections, &(&1["section"] == name))

  defp loop!(root, args),
    do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, root: root) end)

  defp db(root),
    do: {length(Ash.read!(Loop)), length(Ash.read!(TaskRun)), Orchestrator.list(root)}

  defp key(change, text),
    do:
      "question:#{change}:" <>
        (:crypto.hash(:sha, text) |> Base.encode16(case: :lower) |> binary_part(0, 8))

  @tag scenario: "coding-loop/FR-693/S1"
  test "the brief stays the start and gains the block", %{dir: dir} do
    {root, _profile, _verdicts} = fixture(dir, %{"add-a-thing" => draft("2026-11-20")})
    LagrangeTestKit.Env.with_env(%{"XDG_CONFIG_HOME" => Path.join(dir, "config")})

    plain = JSON.decode!(loop!(root, ~w(brief --orchestrator --json --read-only)))
    full = JSON.decode!(loop!(root, ~w(brief --orchestrator --opening --json --read-only)))

    assert full["body"] == plain["body"]
    assert full["state_hash"] == plain["state_hash"]
    refute plain["body"] =~ "opening"
    assert Enum.map(full["opening"], & &1["section"]) == @sections

    for s <- full["opening"], do: assert(s["source"] != nil and s["as_of"] != nil)

    assert [%{"name" => "here", "state" => "ready"}] = section(full["opening"], "hosts")["data"]

    assert [%{"change" => "add-a-thing", "evidence" => "Evidence: " <> _}] =
             section(full["opening"], "proposals")["data"]

    unfinished = section(full["opening"], "unfinished")["data"]

    assert %{"kind" => "change", "change" => "c", "open_tasks" => 2, "act" => "run c"} in unfinished

    assert Enum.any?(unfinished, &(&1["kind"] == "parked" and &1["change"] == "c"))

    text = loop!(root, ~w(brief --orchestrator --opening --read-only))
    [brief, block] = String.split(text, "opening: ", parts: 2)
    assert brief =~ "state-hash: #{plain["state_hash"]}"
    assert [_ | _] = JSON.decode!(block)
  end

  test "metrics name the targets a change missed", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{})

    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{
        repo_root: root,
        kind: "turn",
        change: "c",
        data: %{"role" => "coder", "wall_ms" => 10_000, "tool_wait_ms" => 6000}
      },
      action: :record
    )

    metrics = section(Opening.build(root, profile, opts(dir, verdicts)), "metrics")["data"]

    assert metrics["missed"] == [%{"change" => "c", "misses" => ["wait"]}]
  end

  @tag scenario: "coding-loop/FR-693/S2"
  test "a failing source is named, not filled", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{"add-a-thing" => draft("2026-11-20")})
    fail = fn -> raise "friction ledger unreadable: eacces\nsecond line" end

    observations =
      root
      |> Opening.build(profile, Keyword.put(opts(dir, verdicts), :friction, fail))
      |> section("observations")

    assert observations["data"]["friction"] == %{
             "unavailable" => "friction ledger unreadable: eacces"
           }

    assert [%{"id" => "v-1"}] = observations["data"]["verdicts"]
    assert is_list(observations["data"]["idle_red"])
  end

  @tag scenario: "coding-loop/FR-693/S3"
  test "the block keeps its cap", %{dir: dir} do
    drafts =
      for n <- 1..500,
          into: %{},
          do: {"draft-#{String.pad_leading("#{n}", 3, "0")}", draft(Date.add(~D[2025-01-01], n))}

    {root, profile, verdicts} = fixture(dir, drafts)
    before = db(root)

    sections = Opening.build(root, profile, opts(dir, verdicts))
    proposals = section(sections, "proposals")

    assert byte_size(JSON.encode!(sections)) < 24_000
    assert proposals["cut"] > 0
    assert length(proposals["data"]) + proposals["cut"] == 500
    assert hd(proposals["data"])["change"] == "draft-500"
    assert db(root) == before
  end

  @tag scenario: "coding-loop/FR-1581/S3"
  test "one opening reads the openspec tree once", %{dir: dir} do
    drafts = for n <- 1..30, into: %{}, do: {"draft-#{n}", draft(Date.add(~D[2025-01-01], n))}
    {root, profile, verdicts} = fixture(dir, drafts)

    unload = fn ->
      for path <-
            Path.wildcard(Path.join(root, "openspec/changes/*/.openspec.yaml"), match_dot: true),
          do: File.write!(path, "schema: lagrange\nstatus: approved\n")

      ""
    end

    sections = Opening.build(root, profile, Keyword.put(opts(dir, verdicts), :friction, unload))

    assert length(section(sections, "proposals")["data"]) == 30

    assert %{"kind" => "change", "change" => "c"} =
             Enum.find(section(sections, "unfinished")["data"], &(&1["kind"] == "change"))
  end

  @tag scenario: "coding-loop/FR-699/S1"
  test "an answered question is not asked again", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{})

    first = "Which currency does the shop show to a guest?"

    data = %{
      "what" => "euros",
      "why" => "the person answered",
      "evidence" => ["openspec/changes/shop/design.md:5"],
      "undo" => "ask again"
    }

    loop!(root, [
      "ledger",
      "put",
      "decision",
      key("shop", first),
      "euros",
      "--data",
      JSON.encode!(data)
    ])

    File.write!(
      Path.join(root, "openspec/changes/shop/design.md"),
      String.replace(@design, "## Open Questions\n", "## Open Questions\n\nTwo remain.\n")
    )

    questions = section(Opening.build(root, profile, opts(dir, verdicts)), "questions")["data"]
    designs = Enum.filter(questions, &(&1["kind"] == "open_question"))

    assert [
             %{
               "change" => "shop",
               "question" => "Do refunds keep the coupon?",
               "source" => "openspec/changes/shop/design.md:9"
             }
           ] = designs

    refute Enum.any?(questions, &(&1["question"] =~ "which theme"))
  end

  test "unfinished work comes in roadmap order with stale branches", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{})
    {_, 0} = System.cmd("git", ["-C", root, "checkout", "-q", "-b", "plan/c/x"])
    File.write!(Path.join(root, "lib/x.ex"), "x\n")
    {_, 0} = System.cmd("git", ["-C", root, "add", "-A"])

    {_, 0} =
      System.cmd("git", ["-C", root, "commit", "-q", "-m", "x"],
        env: [{"GIT_COMMITTER_DATE", "2026-11-01T00:00:00Z"}]
      )

    {_, 0} = System.cmd("git", ["-C", root, "checkout", "-q", "main"])

    unfinished =
      Opening.build(root, profile, opts(dir, verdicts) ++ [now: ~U[2026-11-05 00:00:00Z]])
      |> section("unfinished")

    assert ["change", "branch", "parked"] = Enum.map(unfinished["data"], & &1["kind"])
    assert %{"branch" => "plan/c/x", "days" => 4} = Enum.at(unfinished["data"], 1)
  end
end
