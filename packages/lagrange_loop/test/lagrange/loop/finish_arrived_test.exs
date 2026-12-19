# protects: coding-loop/FR-269 a change whose every task was ticked before the run is archived and landed without a coder
defmodule Lagrange.Loop.FinishArrivedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  defp fixture(dir, files \\ %{}, test \\ @keyed) do
    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")

    change =
      planned("status: approved\n", %{tasks: ticked, spec: @spec_text, files: files})

    repo!(dir, %{"c" => change},
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]",
      files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => test}
    )
  end

  defp archived?(root),
    do: Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) != []

  @tag scenario: "coding-loop/FR-269/S1"
  test "coding-loop/FR-269/S1 a change ticked on the base is archived and lands without a coder",
       %{dir: dir} do
    root = fixture(dir)
    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], [], review: review)

    assert ScriptedAgent.requests(script) == []
    assert ScriptedAgent.requests(review) == []
    assert git!(root, ["log", "--first-parent", "--format=%s", "main"]) == "c\nfixture"
    assert git!(root, ["log", "-1", "--format=%s", "main^2"]) == "c: archive"
    assert archived?(root)
    refute File.dir?(Path.join(root, "openspec/changes/c"))
    assert [_] = events(loop, "archived")
    assert [_] = events(loop, "landed")
  end

  @tag scenario: "coding-loop/FR-269/S2"
  test "coding-loop/FR-269/S2 a reason against the archive parks the change with it",
       %{dir: dir} do
    root = fixture(dir, %{"openspec/changes/c/scr/1.md" => "# SCR 1\n\nNarrow the level.\n"})
    head = git!(root, ["rev-parse", "main"])

    {{:ok, :waiting, _loop}, script} = run_loop(root, ["c"], [], review: [verdict("pass")])

    assert ScriptedAgent.requests(script) == []
    assert git!(root, ["rev-parse", "main"]) == head
    refute archived?(root)

    assert [item] = Enum.filter(Lagrange.Loop.Inbox.items(root), &is_nil(&1.closed_at))
    assert item.addressee == "person"
    assert item.change == "c"
    assert item.reason =~ "SCR 1.md is undecided"
    assert item.key == "finish:c:archive_ready"
  end

  @tag scenario: "coding-loop/FR-269/S3"
  test "coding-loop/FR-269/S3 a red landing gate on the archived tree goes to a repair, then lands",
       %{dir: dir} do
    root = fixture(dir)
    head = git!(root, ["rev-parse", "main"])

    check = fn wt, gate, _base, _opts ->
      c = check(wt)

      red =
        gate == "prepush" and Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) != [] and
          not File.exists?(Path.join(wt, "lib/fixed.ex"))

      findings =
        if red,
          do: [
            %{step: "test", file: nil, line: nil, message: "the archived tree is red", fix: nil}
            | c.findings
          ],
          else: c.findings

      %{c | findings: findings, passed: findings == [], failing: Enum.map(findings, & &1.step)}
    end

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/fixed.ex" => "ok"}}],
        review: [verdict("pass")],
        check: check
      )

    assert [repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "Tasks: finish-1"
    assert repair.prompt =~ "the archived tree is red"
    assert [%{data: %{"kind" => "gate", "task" => "finish-1"}}] = events(loop, "finish_repair")
    assert [_] = events(loop, "landed")
    refute git!(root, ["rev-parse", "main"]) == head
    assert archived?(root)
  end

  @tag scenario: "coding-loop/FR-269/S8"
  test "coding-loop/FR-269/S8 a scenario the archived tree leaves unlinked goes to a repair, then lands",
       %{dir: dir} do
    root = fixture(dir, %{}, String.replace(@keyed, "  @tag scenario: \"#{@req}/S1\"\n", ""))

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"test/c_test.exs" => @keyed}}], review: [verdict("pass")])

    assert [repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "Tasks: finish-1"
    assert repair.prompt =~ "#{@req}/S1 has no test keyed by it"
    assert [%{data: %{"kind" => "archive_ready"}}] = events(loop, "finish_repair")
    assert [_] = events(loop, "landed")
    assert archived?(root)
    refute Enum.any?(Lagrange.Loop.Inbox.items(root), &(&1.key == "finish:c:archive_ready"))
  end
end
