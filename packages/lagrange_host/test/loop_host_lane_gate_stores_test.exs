# protects: deployment/FR-545/S1, the converge makes the six recorded-pass stores in each `<repo>.passes`
defmodule LagrangeHost.LoopHostLaneGateStoresTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @stores ~w(passes skipped failed durations steady steps)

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
echo "mix $* in $(pwd)" >> "$STUB_LOG"
case "$1" in
  deps.get) mkdir -p deps ;;
  compile) mkdir -p _build ;;
esac
exit 0
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  # `demo` is proven by prepush only, `gate` is a lane-gate row only, so each
  # task file makes its own `.passes`.
  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [
          %{"name" => "demo", "branch" => "develop", "prepush" => true, "lane_gate" => false},
          %{"name" => "gate", "branch" => "develop", "lane_gate" => true}
        ],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      work = Path.join(dir, "work")
      File.write!(Path.join(work, "mix.exs"), "defmodule Demo.MixProject do\nend\n")
      git(~w(add mix.exs), cd: work)
      git(~w(commit -q -m mix), cd: work)
      git(~w(push -q #{Path.join(dir, "srv/git/demo.git")} develop), cd: work)
      gate = Path.join(dir, "srv/git/gate.git")
      git(~w(init -q --bare --initial-branch=develop #{gate}))
      git(~w(push -q #{gate} develop), cd: work)
      for repo <- ~w(demo gate), do: File.mkdir_p!(Path.join(dir, "srv/git/#{repo}.passes"))
      %{}
    end)
  end

  setup context, do: copy(context)

  @tag scenario: "deployment/FR-545/S1"
  test "the converge makes the six stores of a bare passes directory, twice", %{tmp_dir: dir} do
    assert {out, 0} = converge(dir)

    for repo <- ~w(demo gate), store <- @stores do
      path = Path.join(dir, "srv/git/#{repo}.passes/#{store}")
      assert File.dir?(path), "#{path} missing:\n" <> out
      assert Bitwise.band(File.stat!(path).mode, 0o7777) == 0o2775, path
    end

    assert {out, 0} = converge(dir)
    assert out =~ ~r/changed=0/, out
  end
end
