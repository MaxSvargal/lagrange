defmodule Gatehouse.Tests.TmpDirTest do
  # protects: two suite runs in one checkout keep their `:tmp_dir` folders
  # apart, and a dead run's folders are cleared (H9).
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.TmpDir

  @moduletag tmp_dir: TmpDir.run()

  @tag subject: "Gatehouse.Tests.TmpDir.run/0"
  test "a run's folder is named for its OS process, so another run gets its own",
       %{tmp_dir: dir} do
    assert Path.basename(dir) == "run-" <> System.pid()
  end

  @tag subject: "Gatehouse.Tests.TmpDir.sweep/1"
  test "the folders of a run that is gone are removed, a live run's are kept",
       %{tmp_dir: dir} do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    gone = Path.join(Path.dirname(dir), "run-" <> String.trim(pid))
    File.mkdir_p!(gone)

    TmpDir.sweep("run-none")

    refute File.exists?(gone)
    assert File.dir?(dir)
  end
end
