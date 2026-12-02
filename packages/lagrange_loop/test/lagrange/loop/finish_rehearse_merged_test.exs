# protects: coding-loop/FR-1543 the finish reruns its merged steps on the rebased head before the landing gate
defmodule Lagrange.Loop.FinishRehearseMergedTest do
  use Lagrange.Loop.Case, async: true

  @req "x/FR-#{300 + 3}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @record "rehearsal.txt"
  @rehearse "git rev-parse HEAD:lib > #{@record}"

  defp fresh?(wt) do
    case File.read(Path.join(wt, @record)) do
      {:ok, text} -> String.trim(text) == git!(wt, ["rev-parse", "HEAD:lib"])
      _missing -> false
    end
  end

  @tag scenario: "coding-loop/FR-1543/S1"
  test "coding-loop/FR-1543/S1 the base changes the loop's code", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" =>
            planned("status: approved\n", %{
              tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
              spec: @spec_text
            })
        },
        config:
          "[models: [coder: \"opus\", fallback: \"sonnet\"], " <>
            "finish: [merged: [#{inspect(@rehearse)}]]]"
      )

    move_base = fn _request ->
      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\n  # base\nend\n")
      git!(root, ["commit", "-q", "-am", "base edit"])
    end

    check = fn wt, gate, _base, _opts ->
      c = check(wt)
      archived = Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) != []

      if gate == "prepush" and archived and not fresh?(wt) do
        red = %{step: "loop.rehearsal", file: @record, line: nil, message: "stale", fix: nil}
        findings = [red | c.findings]
        %{c | findings: findings, passed: false, failing: Enum.map(findings, & &1.step)}
      else
        c
      end
    end

    steps = [%{write: %{"lib/c1.ex" => "ok", @record => "stale\n"}, run: move_base}]

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], steps, review: [verdict("pass")], check: check)

    assert events(loop, "land_red") == []
    assert [_] = events(loop, "landed")
    assert git!(root, ["show", "main:" <> @record]) == git!(root, ["rev-parse", "main:lib"])
    assert git!(root, ["show", "main:lib/app.ex"]) =~ "# base"
  end
end
