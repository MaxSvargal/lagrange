defmodule Gatehouse.OpenSpec.ArchiveIndexArchiveTest do
  # protects: verification/FR-1291 an archive without its index row fails a gate
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, change: 3, config: 2]

  alias Gatehouse.OpenSpec.ArchiveIndex

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @req "fixture-x/FR-#{400 + 64}"

  @tag scenario: "verification/FR-1291/S2"
  test "verification/FR-1291/S2 an archive with no index write fails the check naming the fix",
       %{tmp_dir: root} do
    config(root, [])
    put(root, "openspec/specs/.keep", "")

    change(root, "add-x", %{
      "proposal.md" => "## Why\n\nItems need a level.\n\n## What Changes\n\n- Keep a level.\n",
      "tasks.md" => "## 1. Work\n\n- [x] 1.1 Keep the level\n",
      "specs/fixture-x/spec.md" => """
      ## ADDED Requirements

      ### Requirement: `#{@req}` - a level

      The app SHALL keep a level.

      #### Scenario: kept
      - **WHEN** an item is saved
      - **THEN** its level is kept
      """
    })

    File.mkdir_p!(Path.join(root, "openspec/changes/archive"))
    ArchiveIndex.write(root)

    assert {_, 0} =
             System.cmd("openspec", ["archive", "add-x", "--yes"],
               cd: root,
               env: [{"OPENSPEC_TELEMETRY", "0"}],
               stderr_to_stdout: true
             )

    assert ArchiveIndex in Gatehouse.OpenSpec.checks()
    assert {:failed, text} = Gatehouse.Gates.run_check(ArchiveIndex, root)
    assert text =~ "add-x has no row"
    assert text =~ "mix gatehouse.openspec.archive_index --write"
  end
end
