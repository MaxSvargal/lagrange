defmodule Gatehouse.OpenSpec.TaskRecordsTest do
  @moduledoc "Every task record is checked across the archive on demand (`verification/FR-1398`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.TaskLedger
  alias Mix.Tasks.Gatehouse.Openspec.Records

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @archived "openspec/changes/archive/2026-11-01-c/tasks.md"

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp records(dir, opts \\ []) do
    TaskLedger.records(
      dir,
      Keyword.merge([openspec_root: "openspec", tick_requires: ["Caught-by:"]], opts)
    )
  end

  @tag scenario: "verification/FR-1398/S1"
  test "a deleted test is reported with the archived tasks.md, its line, the label and the path",
       %{tmp_dir: dir} do
    put!(dir, @archived, """
    ## 1. Work

    - [x] 1.1 Add the thing.
      Caught-by: test/a_test.exs:3 -- "x"
    - [ ] 1.2 Not yet.
      Caught-by: test/gone_test.exs -- "open tasks are not records"
    """)

    assert records(dir) == [{@archived, 4, "Caught-by", "test/a_test.exs"}]

    put!(
      dir,
      ".gatehouse.exs",
      ~s([extensions: [Gatehouse.OpenSpec], openspec: [tick_requires: ["Caught-by:"]]])
    )

    line =
      capture_io(fn ->
        Gatehouse.Config.with_scoped(:root, dir, fn ->
          assert catch_exit(Records.run([])) == {:shutdown, 1}
        end)
      end)

    assert line =~ @archived <> ":4"
    assert line =~ "Caught-by"
    assert line =~ "test/a_test.exs"
  end

  @tag scenario: "verification/FR-1398/S2"
  test "an archived change path and a removed file pass", %{tmp_dir: dir} do
    put!(dir, "openspec/changes/archive/2026-11-01-c/contract/x_test.exs", "")
    put!(dir, "removed.tsv", "test/deleted_test.exs\tretired by change 192\n")

    put!(dir, "openspec/changes/d/tasks.md", """
    - [x] 1.1 Grade it.
      Caught-by: openspec/changes/c/contract/x_test.exs -- "graded"
    - [x] 1.2 Retire it.
      Caught-by: `test/deleted_test.exs` -- "retired"
    """)

    assert records(dir, removed_files: "removed.tsv") == []

    assert records(dir) == [
             {"openspec/changes/d/tasks.md", 4, "Caught-by", "test/deleted_test.exs"}
           ]
  end

  @tag scenario: "verification/FR-1398/S2"
  test "an open change's tasks are read beside the archive's", %{tmp_dir: dir} do
    put!(dir, "openspec/changes/e/tasks.md", """
    - [x] 1.1 Open.
      Caught-by: test/e_test.exs -- "gone"
    """)

    assert [{"openspec/changes/e/tasks.md", 2, "Caught-by", "test/e_test.exs"}] = records(dir)
  end
end
