# protects: a converge removes the drop-in 30-real-mix.conf of a loop unit and restarts the unit once the unit's own
# mix has `elixir` beside it, and keeps the drop-in while the unit still names a mix without one (coding-loop/FR-2228/S3)
defmodule LagrangeHost.LoopHostUnitDropinTest do
  use ExUnit.Case, async: true

  import LagrangeHost.UnitRestartFixture

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir}, do: prepare(dir)

  defp exe!(file) do
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "#!/bin/sh\n")
    File.chmod!(file, 0o755)
    file
  end

  defp unit!(dir, mix) do
    unit = Path.join(home(dir, "dev1"), ".config/systemd/user/#{unit()}")
    File.write!(unit, "[Service]\nExecStart=#{mix} lagrange.loop watch\n")
    dropin = Path.join(unit <> ".d", "30-real-mix.conf")
    File.mkdir_p!(Path.dirname(dropin))

    File.write!(
      dropin,
      "[Service]\nExecStart=\nExecStart=/opt/elixir/bin/mix lagrange.loop watch\n"
    )

    dropin
  end

  @tag scenario: "coding-loop/FR-2228/S3"
  test "a unit on the toolchain mix loses the drop-in and restarts", %{tmp_dir: dir} do
    mix = exe!(Path.join(dir, "elixir/bin/mix"))
    exe!(Path.join(dir, "elixir/bin/elixir"))
    dropin = unit!(dir, mix)
    before = restarts(dir)

    {out, 0} = converge(dir, owner())

    refute File.exists?(dropin), out
    assert restarts(dir) == before + 1, out
  end

  @tag scenario: "coding-loop/FR-2228/S3"
  test "a unit still on the wrapper keeps the drop-in", %{tmp_dir: dir} do
    dropin = unit!(dir, exe!(Path.join(dir, "local/bin/mix")))
    before = restarts(dir)

    {out, 0} = converge(dir, owner())

    assert File.exists?(dropin), out
    assert restarts(dir) == before, out
  end
end
