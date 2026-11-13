defmodule Gatehouse.OpenSpec.PersonFilesTest do
  # protects: a person-only action lives under person/ with its manifest, and a task points at it by one marker (verification/FR-1118)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PersonFiles

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @diff """
  diff --git a/.gatehouse.exs b/.gatehouse.exs
  --- a/.gatehouse.exs
  +++ b/.gatehouse.exs
  @@ -1 +1 @@
  -[]
  +[base: "main"]
  """

  defp findings(root), do: root |> PersonFiles.findings() |> messages()

  @tag scenario: "verification/FR-1118/S1"
  test "a complete manifest passes", %{tmp_dir: root} do
    change(root, "a", %{
      "person/001-gatehouse-exs.patch" =>
        "Recommended: apply as is\nBlast-radius: contained\n\n" <> @diff,
      "person/002-sign-in.md" => """
      ---
      Recommended: sign in with the team account
      Blast-radius: coupled
      Command: gh auth login
      Covers: openspec/changes/a/tasks.md#1.2
      Due: 2026-12-01
      ---

      # Sign the CLI in
      """,
      "tasks.md" => """
      ## 1. Work

      - [ ] 1.1 {person: person/001-gatehouse-exs.patch} Set the base
      - [x] 1.2 Write the code
        {person: person/002-sign-in.md}
      """
    })

    assert findings(root) == []
    assert PersonFiles in Gatehouse.OpenSpec.checks()
  end

  @tag scenario: "verification/FR-1118/S2"
  test "a patch outside the folder is reported with its move", %{tmp_dir: root} do
    change(root, "a", %{
      "patches/gatehouse-brief.patch" => "Recommended: apply\n\n" <> @diff,
      "principle-x.patch" => @diff
    })

    assert [brief, top] = findings(root)
    assert brief =~ "openspec/changes/a/patches/gatehouse-brief.patch"
    assert brief =~ "move it to person/"
    assert top =~ "openspec/changes/a/principle-x.patch"
    assert top =~ "move it to person/"
  end

  @tag scenario: "verification/FR-1118/S3"
  test "a manifest without its risk names the missing line", %{tmp_dir: root} do
    change(root, "a", %{
      "person/002-sign-in.md" =>
        "Recommended: sign in\nCommand: gh auth login\n\nBlast-radius: coupled\n",
      "person/003-key.md" => "Recommended: rotate\nBlast-radius: severe\nCommand: rotate\n"
    })

    assert [missing, other] = findings(root)
    assert missing =~ "openspec/changes/a/person/002-sign-in.md"
    assert missing =~ "`Blast-radius:`"
    refute missing =~ "`Command:`"
    assert other =~ "openspec/changes/a/person/003-key.md"
    assert other =~ "contained, coupled or critical"
  end

  @tag scenario: "verification/FR-1118/S4"
  test "a legacy marker is reported with the fix", %{tmp_dir: root} do
    change(root, "a", %{
      "tasks.md" => """
      ## 2. Work

      - [ ] 2.1 Write the code; `Needs-person:` lines are read
      - [ ] 2.2 (attended) Apply the hook patch
      - [ ] 2.3 {person: answer the SCR}

      ## 4. Land

      - [x] 4.1 Land it
        Needs-person: apply `patches/gatehouse-brief.patch`
      """
    })

    assert [attended, unnamed, needs] = findings(root)
    assert attended =~ "openspec/changes/a/tasks.md"
    assert attended =~ "2.2"
    assert attended =~ "mark it {person: person/<file>}"
    assert unnamed =~ "2.3"
    assert unnamed =~ "names no file"
    assert needs =~ "4.1"
    assert needs =~ "mark it {person: person/<file>}"
  end
end
