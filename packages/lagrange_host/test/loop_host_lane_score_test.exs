defmodule LagrangeHost.LoopHostLaneScoreTest do
  # protects: deployment/FR-12294 every lane unit of a loop account takes the OOM score of a loop run, whoever starts it
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do shift; done
shift
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
|
  }

  @tag scenario: "deployment/FR-12294/S1"
  test "S1 the drop-in of every lane holds the score a loop run starts with", %{tmp_dir: dir} do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    slices = fn ->
      {out, 0} =
        play(
          dir,
          %{
            "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
            "lagrange_acct" => %{"name" => user()},
            "lagrange_acct_home" => Path.join(dir, "home"),
            "lagrange_acct_uid" => String.trim(uid),
            "lagrange_acct_gid" => String.trim(gid)
          },
          ~w(slices.yml),
          [{"STUB_LOG", Path.join(dir, "log")}]
        )

      out
    end

    slices.()
    limits = Path.expand("../../lagrange_loop/lib/lagrange/loop/limits.ex", __DIR__)
    [score] = Regex.run(~r/OOMScoreAdjust=\d+/, File.read!(limits))

    dropin = Path.join(dir, "home/.config/systemd/user/lane-.service.d/90-lagrange-oom.conf")
    assert File.read!(dropin) =~ "\n[Service]\n#{score}\n"
    assert File.read!(Path.join(dir, "log")) =~ "systemctl --user daemon-reload"
    assert slices.() =~ "changed=0"
  end
end
