defmodule Gatehouse.Tests.LanesBuildLockTest do
  # protects: lanes with their own TMPDIR share Mix's build lock, so two lanes of one directory never compile one _build at once
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Gatehouse.Tests.Lanes/share-build-lock"
  test "a Mix run under a lane's TMPDIR takes its build lock in the gate's lock directory",
       %{tmp_dir: tmp} do
    lane = Path.join(tmp, "t0")
    File.mkdir_p!(lane)
    Lanes.share_build_lock(lane)
    probe = "probe-#{System.unique_integer([:positive])}"

    # What Mix.Sync.Lock joins its lock path to, computed inside a run whose TMPDIR is the lane's.
    script = """
    Mix.start()
    base = Path.join(System.tmp_dir!(), "mix_lock_user\#{Mix.Utils.detect_user_id!()}")
    File.mkdir_p!(base)
    File.write!(Path.join(base, #{inspect(probe)}), "")
    """

    {out, 0} =
      System.cmd("elixir", ["-e", script], env: [{"TMPDIR", lane <> "/"}], stderr_to_stdout: true)

    shared = Path.join(System.tmp_dir!(), "mix_lock_user#{Mix.Utils.detect_user_id!()}")
    on_exit(fn -> File.rm(Path.join(shared, probe)) end)

    assert File.exists?(Path.join(shared, probe)), out
  end

  @tag subject: "Gatehouse.Tests.Lanes/share-build-lock"
  test "linking twice keeps the one link", %{tmp_dir: tmp} do
    link = Lanes.share_build_lock(tmp)
    assert Lanes.share_build_lock(tmp) == link
    assert {:ok, _target} = File.read_link(link)
  end
end
