defmodule Mix.Tasks.Gatehouse.Openspec.ClosedTest do
  # protects: the closed-task count counts each task ticked since FROM once, an archived change's ticks not again
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "tasks ticked since FROM count once, an archive move counts none", %{tmp_dir: root} do
    git_init(root)
    put(root, "openspec/changes/a/tasks.md", "- [x] 1.1 one\n- [ ] 1.2 two\n")
    commit(root, "from")
    {from, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)

    File.rm_rf!(Path.join(root, "openspec/changes/a"))
    put(root, "openspec/changes/archive/2026-12-21-a/tasks.md", "- [x] 1.1 one\n- [x] 1.2 two\n")
    put(root, "openspec/changes/b/tasks.md", "  - [x] 2.1 three\n- [ ] 2.2 four\n")
    commit(root, "to")

    out =
      Gatehouse.Config.with_scoped(:root, root, fn ->
        capture_io(fn ->
          Mix.Tasks.Gatehouse.Openspec.Closed.run([String.trim(from), "--to", "HEAD"])
        end)
      end)

    assert String.trim(out) == "2"
  end
end
