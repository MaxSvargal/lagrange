defmodule Gatehouse.Tests.TmpDirTest do
  # protects: two suite runs in one checkout keep their `:tmp_dir` folders
  # apart, and a dead run's folders are cleared (H9); a test folder with no
  # repository of its own is never read by git as the enclosing checkout.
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

  # The suite runs inside a checkout, so without the fence git would answer
  # here with that checkout's repository, and a spawned gate would read its
  # branches (the stale-main refusal of testing/FR-1234 on a seat clone).
  @tag subject: "Gatehouse.Tests.TmpDir.run/0"
  test "git finds no repository in a test folder that has none of its own",
       %{tmp_dir: dir} do
    {out, status} =
      System.cmd("git", ["-C", dir, "rev-parse", "--git-dir"], stderr_to_stdout: true)

    assert status != 0, "git read #{inspect(String.trim(out))} as the test folder's repository"
    assert out =~ "not a git repository"

    {_, child} =
      System.cmd("sh", ["-c", "git -C \"$0\" rev-parse --git-dir", dir], stderr_to_stdout: true)

    assert child != 0
  end
end
