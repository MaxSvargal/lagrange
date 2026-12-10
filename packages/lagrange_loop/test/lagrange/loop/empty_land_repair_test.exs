# protects: coding-loop/FR-1544 a landing repair whose commit changes no file is a failed round, named in the next ask
defmodule Lagrange.Loop.EmptyLandRepairTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 5}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp red_when_archived(wt, gate) do
    c = check(wt)

    if gate == "prepush" and Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) != [] do
      red = %{step: "test", file: nil, line: nil, message: "the archived tree is red", fix: nil}
      findings = [red | c.findings]
      %{c | findings: findings, passed: false, failing: Enum.map(findings, & &1.step)}
    else
      c
    end
  end

  @tag scenario: "coding-loop/FR-1544/S1"
  test "coding-loop/FR-1544/S1 a repair commits nothing", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    root =
      repo!(dir, %{"c" => change}, config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}, %{}],
        review: [verdict("pass")],
        check: fn wt, gate, _base, _opts -> red_when_archived(wt, gate) end
      )

    assert [_task, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "the archived tree is red"
    assert [%{data: %{"commit" => sha}}] = events(loop, "repair_empty")
    assert [_] = events(loop, "finish_repair")

    assert [item] = Enum.filter(Lagrange.Loop.Inbox.items(root), &is_nil(&1.closed_at))
    assert item.reason =~ "the last repair's commit #{sha} changed no file"
    assert item.reason =~ "the archived tree is red"
  end
end
