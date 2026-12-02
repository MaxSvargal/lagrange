# protects: verification/FR-1291 the loop's archive commit carries the archive index row
defmodule Lagrange.Loop.FinishArchiveIndexTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.ArchiveIndex
  alias Lagrange.Loop.Finish

  @req "x/FR-#{400 + 64}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """
  @index "openspec/changes/archive/INDEX.tsv"
  @header "date\tchange\tlevel\tcapabilities\tadded\tmodified\tremoved\trenamed\twhy\n"

  @tag scenario: "verification/FR-1291/S1"
  test "verification/FR-1291/S1 the loop's archive commit holds the row", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: "## 1. Work\n\n- [x] 1.1 Edit `lib/app.ex`\n",
        spec: @spec_text
      })

    root = repo!(dir, %{"add-x" => change}, files: %{@index => @header})

    assert {:ok, _sha} = Finish.archive(root, "add-x")

    committed = git!(root, ["show", "--name-only", "--format=", "HEAD"])
    assert committed =~ ~r"^openspec/changes/archive/\d{4}-\d{2}-\d{2}-add-x/"m
    assert committed =~ @index
    assert File.read!(Path.join(root, @index)) =~ ~r/^\d{4}-\d{2}-\d{2}\tadd-x\t/m
    assert ArchiveIndex.findings(root) == []
  end
end
