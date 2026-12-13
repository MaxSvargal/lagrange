# protects: deployment/FR-349/S1 the loop_host role writes lagrange-runs.slice with memory
# ceilings below app.slice's, and a second converge changes nothing
defmodule LagrangeHost.LoopHostRunsSliceTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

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
        "lagrange_loop_slice_units" => Path.join(dir, "system")
      },
      ~w(slices.yml),
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp setting(body, key) do
    [_, value] = Regex.run(~r/^#{key}=(\d+)%$/m, body)
    String.to_integer(value)
  end

  @tag scenario: "deployment/FR-349/S1"
  @tag scenario: "deployment/FR-9339/S1"
  test "S1 the runs slice holds both ceilings below app.slice's and settles", %{tmp_dir: dir} do
    {out, 0} = converge(dir)
    assert out =~ ~r/changed=[1-9]/, out

    user = Path.join(dir, "home/.config/systemd/user")
    runs = File.read!(Path.join(user, "lagrange-runs.slice"))
    work = File.read!(Path.join(user, "app.slice.d/10-lagrange.conf"))

    assert runs =~ ~r/^\[Slice\]$/m, runs
    assert setting(runs, "MemoryHigh") < setting(work, "MemoryHigh"), runs <> work
    assert setting(runs, "MemoryMax") < setting(work, "MemoryMax"), runs <> work
    assert setting(runs, "MemoryHigh") < setting(runs, "MemoryMax"), runs
    assert File.read!(Path.join(dir, "log")) =~ "systemctl --user daemon-reload"

    {again, 0} = converge(dir)
    assert again =~ "changed=0", again
  end
end
