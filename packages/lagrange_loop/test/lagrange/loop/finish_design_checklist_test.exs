# protects: coding-loop/FR-2178 a review holds the diff against the cited design decisions and refuses a nil tenant
defmodule Lagrange.Loop.FinishDesignChecklistTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp fixture(dir, extra \\ %{}) do
    change =
      planned(
        "status: approved\n",
        Map.merge(
          %{
            tasks: tasks(["1.1 Edit `lib/c1.ex` per D1 {tokens: 1000}"]),
            design: "# Design\n\n- **D1** keep the level.\n",
            spec: @spec_text
          },
          extra
        )
      )

    repo!(dir, %{"c" => change}, config: @config)
  end

  defp coder(content \\ "defstruct [:tenant_id]"),
    do: [%{write: %{"lib/c1.ex" => content}}, %{write: %{"lib/c1.ex" => content <> " "}}]

  defp pass(checklist),
    do: %{note: %{"verdict" => "pass", "findings" => [], "checklist" => checklist}}

  defp answer(subject, answer, evidence \\ ""),
    do: %{"subject" => subject, "answer" => answer, "evidence" => evidence}

  defp run(root, reviews) do
    review = ScriptedAgent.start(reviews)
    {result, script} = run_loop(root, ["c"], coder(), review: review)
    {result, script, review}
  end

  @tag scenario: "coding-loop/FR-2178/S1"
  test "a departure from a cited decision blocks a pass", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, loop}, _, review} =
      run(root, [
        pass([answer("D1", "departed"), answer("tenant_id", "met", "test/c_test.exs:3")]),
        pass([
          answer("D1", "met", "lib/c1.ex:1"),
          answer("tenant_id", "met", "test/c_test.exs:3")
        ])
      ])

    [first, _second] = ScriptedAgent.requests(review)
    assert first.prompt =~ "openspec/changes/c/design.md"
    assert first.prompt =~ "design decisions a task cites: D1"

    assert [%{data: blocked}, %{data: passed}] = events(loop, "reviewed")
    assert blocked["verdict"] == "block"
    assert blocked["blocking"] == 1
    assert Enum.any?(blocked["findings"], &(&1 =~ "design decision D1: departed"))
    assert passed["verdict"] == "pass"
  end

  @tag scenario: "coding-loop/FR-2178/S2"
  test "a tenant field without a nil test blocks", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, loop}, _, review} =
      run(root, [
        pass([answer("D1", "met", "lib/c1.ex:1")]),
        pass([
          answer("D1", "met", "lib/c1.ex:1"),
          answer("tenant_id", "met", "test/c_test.exs:3")
        ])
      ])

    [first, _second] = ScriptedAgent.requests(review)
    assert first.prompt =~ "tenant fields the diff adds or changes: tenant_id"

    assert [%{data: blocked} | _] = events(loop, "reviewed")
    assert blocked["blocking"] == 1
    assert Enum.any?(blocked["findings"], &(&1 =~ "tenant field tenant_id: unanswered"))
  end

  @tag scenario: "coding-loop/FR-2178/S3"
  test "answered subjects pass", %{dir: dir} do
    root = fixture(dir)
    scr = Path.join(root, "openspec/changes/c/scr/d1-level.md")
    write!(root, "openspec/changes/c/scr/d1-level.md", "# D1 level\n\nStatus: accepted\n")
    assert File.exists?(scr)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "scr"])

    checklist = [answer("D1", "scr", "d1-level"), answer("tenant_id", "met", "test/c_test.exs:3")]
    {{:ok, :converged, loop}, _, _} = run(root, [pass(checklist)])

    assert [%{data: %{"verdict" => "pass", "checklist" => ^checklist, "blocking" => 0}}] =
             events(loop, "reviewed")
  end

  @tag scenario: "coding-loop/FR-2178/S3"
  test "an scr that is not accepted blocks", %{dir: dir} do
    root = fixture(dir)
    write!(root, "openspec/changes/c/scr/d1-level.md", "# D1 level\n\nStatus: proposed\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "scr"])

    {{:ok, _, loop}, _, _} =
      run(root, [
        pass([answer("D1", "scr", "d1-level"), answer("tenant_id", "met", "t:1")]),
        pass([answer("D1", "met", "lib/c1.ex:1"), answer("tenant_id", "met", "t:1")])
      ])

    assert [%{data: blocked} | _] = events(loop, "reviewed")
    assert Enum.any?(blocked["findings"], &(&1 =~ "not an accepted SCR"))
  end
end
