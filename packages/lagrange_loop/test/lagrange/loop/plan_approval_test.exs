# protects: coding-loop/FR-027 a plan lands approved under the person's rule only when nothing widens what the person approved
# protects: coding-loop/FR-018 a plan run never approves its own change
defmodule Lagrange.Loop.PlanApprovalTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"
  @openspec "[proposed_contract: \"proposed/contract.yaml\", validate: [\"true\"]]"
  @proposal "# c\n\nAdds a reorder level to App.Stock.Item in the stock app.\n"
  @req "x/FR-#{100 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a reorder level

  The stock app SHALL keep a reorder level per item.

  #### Scenario: a level {##{@req}/S1}
  - **WHEN** an item is saved with a level
  - **THEN** the level is kept
  """

  defp fixture(dir, opts \\ []) do
    radius = Keyword.get(opts, :radius, "coupled")
    approval = Keyword.get(opts, :approval, ":auto")
    status = Keyword.get(opts, :status, "approved")
    change = Map.put(unplanned("status: #{status}\n"), :radius, radius)

    repo!(dir, %{"c" => change},
      config: "[plan_approval: #{approval}, #{@models}]",
      openspec: @openspec,
      files: %{
        "openspec/changes/c/proposal.md" => @proposal,
        "openspec/changes/c/specs/x/spec.md" => @spec_text
      }
    )
  end

  defp plan(resources \\ [{"App.Stock.Item", "modified"}]),
    do: plan_files("c", ["1.1 Do the work {tokens: 1000}"], contract_of(resources, ["stock"]))

  defp head_message(root), do: git!(root, ["log", "-1", "--format=%B", "main^2"])

  defp inbox(root), do: Lagrange.Loop.Inbox.items(root)

  test "coding-loop/FR-027/S1 a plan the reviewer passes lands approved by the person's rule",
       %{dir: dir} do
    root = fixture(dir)
    rule = git!(root, ["log", "-1", "--format=%H", "--", ".gatehouse.exs"])
    approval = git!(root, ["log", "-1", "--format=%H", "--", "openspec/changes/c/.openspec.yaml"])

    {{:ok, :converged, loop}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("pass")])

    assert meta(root, "c") =~ "status: approved"
    assert File.exists?(Path.join(root, "openspec/changes/c/contract.yaml"))

    message = head_message(root)
    assert message =~ "Approved-By: runner"
    assert message =~ "Approval-Rule: loop.plan_approval=auto"
    assert message =~ "Person: Loop <loop@example.com>"
    assert message =~ "Rule-Commit: #{rule} Loop <loop@example.com>"
    assert message =~ "Approval-Commit: #{approval}"
    assert message =~ ~r/Reviewer-Session: session-\d+-1/
    assert [%{data: %{"approved" => true, "reasons" => []}}] = events(loop, "plan_landed")
    assert inbox(root) == []

    assert tick(root).start == [["c"]]
  end

  test "coding-loop/FR-027/S2 a reviewer finding lands the plan as a draft with one question",
       %{dir: dir} do
    root = fixture(dir, status: "draft")

    finding = %{
      "file" => "openspec/changes/c/tasks.md",
      "line" => 3,
      "message" => "1.1 adds a report"
    }

    {{:ok, :converged, _}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("pass", [finding])])

    assert meta(root, "c") =~ "status: draft"
    assert [item] = inbox(root)
    assert item.reason =~ "openspec/changes/c/tasks.md:3 1.1 adds a report"
    decision = tick(root)
    assert decision.start == []
  end

  test "coding-loop/FR-027/S3 a contract wider than the proposal lands as a draft naming the resource",
       %{dir: dir} do
    root = fixture(dir, radius: "contained", status: "draft")
    wider = plan([{"App.Stock.Item", "modified"}, {"App.Ledger.Entry", "modified"}])

    {{:ok, :converged, _}, _} = run_plan(root, "c", [%{write: wider}], review: [verdict("pass")])

    assert meta(root, "c") =~ "status: draft"
    assert [item] = inbox(root)
    assert item.reason =~ "the contract names the resource App.Ledger.Entry"
    refute item.reason =~ "App.Stock.Item,"
  end

  test "coding-loop/FR-027/S4 under human approval no reviewer runs and the plan lands as a draft",
       %{dir: dir} do
    root = fixture(dir, approval: ":human", status: "draft")
    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, _}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [agent_opts: [script: review]])

    assert ScriptedAgent.requests(review) == []
    assert meta(root, "c") =~ "status: draft"
    assert inbox(root) == []
  end

  test "coding-loop/FR-027/S5 the runner lands through the library; the command refuses a runner",
       %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, _}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("pass")])

    refute File.exists?(Path.join(root, "openspec/changes/c/proposed/contract.yaml"))
    assert File.exists?(Path.join(root, "openspec/changes/c/contract.yaml"))
    message = head_message(root)
    assert message =~ "Approved-By: runner"
    assert message =~ "Approval-Rule: loop.plan_approval=auto"
    refute message =~ "Approved-By-Rule:"
    assert message =~ "Person: Loop <loop@example.com>"

    head = git!(root, ["rev-parse", "HEAD"])

    assert {:error, refusal} =
             Gatehouse.OpenSpec.Approve.approve(root, ["c"], actor: :runner, commit: true)

    assert refusal =~ "runner"
    assert git!(root, ["rev-parse", "HEAD"]) == head
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  test "coding-loop/FR-018/S2 a plan run that writes status: approved fails its check and lands nothing",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned()},
        config: "[plan_approval: :human, #{@models}]",
        openspec: @openspec
      )

    head = git!(root, ["rev-parse", "main"])
    yaml = "openspec/changes/c/.openspec.yaml"
    approving = Map.put(plan(), yaml, String.replace(meta(root, "c"), "draft", "approved"))

    {{:ok, outcome, _}, script} =
      run_plan(root, "c", List.duplicate(%{write: approving}, 8))

    assert outcome != :converged
    [_first, repair | _] = ScriptedAgent.requests(script)
    assert repair.prompt =~ yaml
    assert repair.prompt =~ "`status: approved`"
    assert git!(root, ["rev-parse", "main"]) == head
  end

  test "coding-loop/FR-018/S1 three drafts approved from a chat: one commit, and the next watch starts them",
       %{dir: dir} do
    :ok = Lagrange.Loop.Limits.set_turns(3)
    drafts = Map.new(~w(a b c), &{&1, planned("status: draft\n")})
    root = repo!(dir, drafts, openspec: "[validate: [\"true\"]]")
    before = git!(root, ["rev-parse", "HEAD"])

    assert tick(root).start == []

    {:ok, %{approved: ["a", "b", "c"], commit: sha}} =
      Gatehouse.OpenSpec.Approve.approve(root, ~w(a b c), actor: :person, commit: true)

    assert git!(root, ["rev-list", "#{before}..HEAD"]) == sha
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])
    Lagrange.Loop.Limits.set_turns(3)
    assert tick(root).start == [["a"], ["b"], ["c"]]
  end
end
