# protects: deployment/FR-1493/S1 the loop_host role sizes heavy.slice from physical memory so two heavy runs fit under MemoryHigh
# protects: deployment/FR-1493/S2 the role marks the account's rootless Docker service for systemd-oomd to avoid, and a second converge changes nothing
defmodule LagrangeHost.LoopHostHeavySliceTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @physical_gb 31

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

  defp converge(dir) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    play(
      dir,
      %{
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_acct" => %{"name" => user()},
        "lagrange_acct_home" => Path.join(dir, "home"),
        "lagrange_acct_uid" => String.trim(uid),
        "lagrange_acct_gid" => String.trim(gid),
        "lagrange_loop_slice_units" => Path.join(dir, "system"),
        "lagrange_loop_heavy_runs" => 2
      },
      ~w(slices.yml),
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp gigabytes(body, key) do
    case Regex.run(~r/^#{key}=(\d+)(%|G)$/m, body) do
      [_, n, "%"] -> String.to_integer(n) * @physical_gb / 100
      [_, n, "G"] -> String.to_integer(n) * 1.0
    end
  end

  @tag scenario: "deployment/FR-1493/S1"
  test "S1 two heavy runs fit under the throttle of a 31 GB host", %{tmp_dir: dir} do
    {out, 0} = converge(dir)
    assert out =~ ~r/changed=[1-9]/, out

    heavy = File.read!(Path.join(dir, "home/.config/systemd/user/heavy.slice"))

    assert gigabytes(heavy, "MemoryHigh") >= 20, heavy
    assert gigabytes(heavy, "MemoryMax") > gigabytes(heavy, "MemoryHigh"), heavy
    assert gigabytes(heavy, "MemoryMax") < @physical_gb, heavy
  end

  @tag scenario: "deployment/FR-1493/S2"
  test "S2 the rootless Docker service is the last unit oomd picks and a second converge settles",
       %{tmp_dir: dir} do
    {_, 0} = converge(dir)

    drop_in = Path.join(dir, "home/.config/systemd/user/docker.service.d/10-lagrange-oomd.conf")
    body = File.read!(drop_in)
    assert body =~ ~r/^\[Service\]$/m, body
    assert body =~ ~r/^ManagedOOMPreference=avoid$/m, body

    {again, 0} = converge(dir)
    assert again =~ "changed=0", again
  end
end
