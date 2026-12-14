# protects: deployment/FR-2630/S2 a converge puts a loop unit in loop.slice through its drop-in, restores a removed or
# hand-edited drop-in and restarts the running unit once onto it, and a converge with the drop-in in place restarts nothing
defmodule LagrangeHost.LoopHostUnitSliceTest do
  use ExUnit.Case, async: true

  import LagrangeHost.UnitRestartFixture

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir}, do: prepare(dir)

  defp dropin(dir),
    do: Path.join(home(dir, "dev1"), ".config/systemd/user/#{unit()}.d/10-loop-slice.conf")

  @tag scenario: "deployment/FR-2630/S2"
  test "the unit runs in loop.slice and a converge in place restarts nothing", %{tmp_dir: dir} do
    assert File.read!(dropin(dir)) =~ ~r/^\[Service\]\nSlice=loop\.slice$/m
    before = restarts(dir)

    {out, 0} = converge(dir, owner())

    assert restarts(dir) == before, out
  end

  @tag scenario: "deployment/FR-2630/S2"
  test "a hand edit of the drop-in is restored and the unit restarts onto it", %{tmp_dir: dir} do
    File.write!(dropin(dir), "[Service]\nSlice=app.slice\n")
    before = restarts(dir)

    {out, 0} = converge(dir, owner())

    assert File.read!(dropin(dir)) =~ ~r/^Slice=loop\.slice$/m, out
    assert restarts(dir) == before + 1, out
  end
end
