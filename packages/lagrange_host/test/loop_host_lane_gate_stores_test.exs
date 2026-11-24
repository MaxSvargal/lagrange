# protects: deployment/FR-545/S1, the converge creates the recorded-pass stores inside `<repo>.passes`, group-writable and
# setgid, so a seat only links them, and a second converge changes nothing
defmodule LagrangeHost.LoopHostLaneGateStoresTest do
  use ExUnit.Case, async: true

  import Bitwise
  import LagrangeHost.LoopHostCase

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @stores ~w(passes durations failed skipped steady steps)

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
exit 0
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}]
    )
  end

  @tag scenario: "deployment/FR-545/S1"
  test "the converge makes the six stores of a bare passes directory, twice", %{tmp_dir: dir} do
    seed_mirror(dir)
    passes = Path.join(dir, "srv/git/demo.passes")
    File.mkdir_p!(passes)

    {out, 0} = converge(dir)

    for name <- @stores do
      stat = File.stat!(Path.join(passes, name))
      assert stat.type == :directory, out
      assert (stat.mode &&& 0o7777) == 0o2775, out
    end

    {out, 0} = converge(dir)
    assert out =~ "changed=0", out
  end
end
