# protects: coding-loop/FR-1542 a finish conflict only in generated files is regenerated, with no repair turn
defmodule Lagrange.Loop.FinishGeneratedConflictTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @index "openspec/changes/archive/INDEX.tsv"
  @header "date\tchange\tlevel\tcapabilities\tadded\tmodified\tremoved\trenamed\twhy\n"
  @req "x/FR-#{300 + 4}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @tag scenario: "coding-loop/FR-1542/S1"
  test "coding-loop/FR-1542/S1 two archives land on one base", %{dir: dir} do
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
        config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]",
        files: %{@index => @header}
      )

    move_base = fn _request ->
      File.write!(
        Path.join(root, "openspec/changes/archive/2026-01-02-other/proposal.md"),
        "# other\n"
      )

      File.write!(Path.join(root, @index), @header <> "2026-01-02\tother\n")
      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "archive other"])
    end

    File.mkdir_p!(Path.join(root, "openspec/changes/archive/2026-01-02-other"))

    steps = [
      %{
        write: %{"lib/c1.ex" => "ok", @index => @header <> "2026-01-01\tbranch-row\n"},
        run: move_base
      }
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps, review: [verdict("pass")])

    assert [_task] = ScriptedAgent.requests(script)
    assert events(loop, "land_conflict") == []
    assert events(loop, "finish_repair") == []
    assert [_] = events(loop, "generated_regenerated")
    assert [_] = events(loop, "landed")

    index = git!(root, ["show", "main:" <> @index])
    refute index =~ "<<<<<<<"
    assert index =~ "\tother\t"
    assert index =~ "\tc\t"
    refute index =~ "branch-row"
  end
end
