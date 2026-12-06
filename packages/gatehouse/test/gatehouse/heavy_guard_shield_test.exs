defmodule Gatehouse.HeavyGuardShieldTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1635, the command a heavy run's guard starts cannot signal every process of the account: kill(-1) is refused with EPERM, a kill of one pid passes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @guard Path.join(:code.priv_dir(:gatehouse), "heavy_guard.pl")

  # Signal 0 sends nothing: an unshielded kill(-1, 0) here signals no process either.
  @script ~S"kill -0 -1; echo every=$?; kill -0 $$; echo own=$?"

  @tag scenario: "testing/FR-1635/S1"
  test "the guarded command gets EPERM for kill(-1) and signals its own pid", %{tmp_dir: dir} do
    record = Path.join(dir, "run.signal")

    assert {out, 0} =
             System.cmd("perl", [@guard, record, "/bin/sh", "-c", @script],
               stderr_to_stdout: true
             )

    assert out =~ "own=0", out
    refute File.exists?(record)

    if :os.type() == {:unix, :linux} do
      assert out =~ "every=1", out
      refute out =~ "runs unshielded", out
    else
      refute out =~ "runs unshielded", out
    end

    # A run of this suite under a guard is shielded already, so the bare shell's
    # kill(-1) may be refused too; its own pid it always signals.
    assert {bare, 0} = System.cmd("/bin/sh", ["-c", @script], stderr_to_stdout: true)
    assert bare =~ "own=0", bare
  end
end
