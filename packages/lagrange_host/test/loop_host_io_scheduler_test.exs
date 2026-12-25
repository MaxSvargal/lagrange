defmodule LagrangeHost.LoopHostIoSchedulerTest do
  # protects: the loop_host role sets the bfq scheduler on the data disks, so the idle IO class of the disk walks
  # holds, through a udev rule and a modules-load entry at the paths of the hand-written ones; off, it removes both.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bins %{
    "modprobe" => "#!/bin/sh\necho \"modprobe $*\" >> \"$STUB_LOG\"\n",
    "udevadm" => "#!/bin/sh\necho \"udevadm $*\" >> \"$STUB_LOG\"\n"
  }

  defp converge(dir, extra) do
    write_bins(dir, @bins)
    log = Path.join(dir, "log")

    vars =
      Map.merge(
        %{
          "lagrange_io_bfq_rule" => Path.join(dir, "etc/udev/rules.d/60-lagrange-bfq.rules"),
          "lagrange_io_bfq_modules" => Path.join(dir, "etc/modules-load.d/bfq.conf"),
          "lagrange_io_bfq_file_owner" => LagrangeHost.LoopHostCase.user()
        },
        extra
      )

    {out, status} = play(dir, vars, ["io_scheduler.yml"], [{"STUB_LOG", log}])
    assert status == 0, out
    {vars, File.read!(log)}
  end

  @tag :local_play
  @tag timeout: 300_000
  test "the role writes the bfq rule for each data disk and the module, and applies them", %{
    tmp_dir: dir
  } do
    File.mkdir_p!(Path.join(dir, "etc/udev/rules.d"))
    File.mkdir_p!(Path.join(dir, "etc/modules-load.d"))
    File.write!(Path.join(dir, "etc/udev/rules.d/60-lagrange-bfq.rules"), "hand-written\n")

    {vars, log} = converge(dir, %{})

    rule = File.read!(vars["lagrange_io_bfq_rule"])
    refute rule =~ "hand-written"

    assert rule =~
             ~s|ACTION=="add\|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]\|vd[a-z]", ATTR{queue/scheduler}="bfq", ATTR{queue/iosched/slice_idle}="0"\n|

    assert File.read!(vars["lagrange_io_bfq_modules"]) =~ ~r/^bfq$/m
    assert log =~ "modprobe bfq\n"
    assert log =~ "udevadm trigger --subsystem-match=block --action=change\n"
  end

  @tag :local_play
  @tag timeout: 300_000
  test "off, the role removes the rule and the module entry and applies nothing", %{
    tmp_dir: dir
  } do
    for name <- ["udev/rules.d/60-lagrange-bfq.rules", "modules-load.d/bfq.conf"] do
      path = Path.join([dir, "etc", name])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "hand-written\n")
    end

    {vars, log} = converge(dir, %{"lagrange_io_bfq" => false})

    refute File.exists?(vars["lagrange_io_bfq_rule"])
    refute File.exists?(vars["lagrange_io_bfq_modules"])
    assert log == ""
  end
end
