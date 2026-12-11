# protects: every prepush run of one repository under one account reads and records its step keys and test passes in one store whichever seat clone runs it, and two repositories keep their stores apart (deployment/FR-410/S1, S2)
defmodule LagrangeHost.LoopHostPrepushStoreTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stub product has one keyed step, `docs`: its key is the content of `mix.lock`, and a pass is
  # an empty file named by the key under the store's `-steps` entry, as `Gatehouse.StepKey` keeps it.
  # Its store name is not `lagrange-test-*`, so the seat links of `deployment/FR-263` do not reach it.
  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S"""
    #!/bin/sh
    case "$1" in prepush|gatehouse.run) ;; *) exit 0 ;; esac
    if [ -n "$GATEHOUSE_PASS_STORE" ]; then steps="$GATEHOUSE_PASS_STORE/demo-test-steps"
    else steps="$(git rev-parse --git-common-dir)/demo-test-steps"; fi
    key="$(git hash-object mix.lock)"
    if [ -e "$steps/$key" ]; then
      echo "docs passed earlier on $key in $(pwd) store=$steps" >> "$STUB_LOG"
    else
      echo "docs ran on $key in $(pwd) store=$steps" >> "$STUB_LOG"
      mkdir -p "$steps" && : > "$steps/$key"
    fi
    """,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE" ;;
  stop) exit 0 ;;
esac
|
  }

  @rows [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true}
  ]

  defp seed_other(dir) do
    mirror = Path.join(dir, "srv/git/other.git")
    work = Path.join(dir, "work-other")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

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
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @rows,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp helper(dir, args) do
    System.cmd(Path.join(dir, "bin/lagrange-prepush"), args,
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_ACTIVE", Path.join(dir, "active")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp settings(dir, name), do: Path.join(home(dir), ".config/lagrange/prepush-#{name}.env")

  defp clone(dir, name, seat),
    do: Path.join(home(dir), "prepush/#{name}#{if seat == 1, do: "", else: "-#{seat}"}")

  defp shared(dir, name), do: Path.join(dir, "srv/git/#{name}.passes")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp s8(sha), do: String.slice(sha, 0, 8)

  # A second commit of the same tree: the same key, another sha, so the start is not attached to the first run.
  defp same_tree(dir, name, branch) do
    mirror = Path.join(dir, "srv/git/#{name}.git")
    parent = git(~w(rev-parse develop), cd: mirror)

    sha = git(~w(commit-tree -m #{branch} #{parent}^{tree} -p #{parent}), cd: mirror)

    git(~w(update-ref refs/heads/#{branch} #{sha}), cd: mirror)
    sha
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      seed_other(dir)
      {out, 0} = converge(dir)
      %{converge_out: out}
    end)
  end

  setup context, do: copy(context)

  test "the settings of each repository name its own store", %{tmp_dir: dir} do
    for name <- ~w(demo other) do
      assert File.read!(settings(dir, name)) =~ "GATEHOUSE_PASS_STORE=#{shared(dir, name)}\n"
    end
  end

  @tag scenario: "deployment/FR-410/S1"
  test "a pass recorded on seat 1 is reused on seat 2", %{tmp_dir: dir} do
    first = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))
    {out, 0} = helper(dir, ["demo", "develop", first])
    assert out =~ "unit lagrange-prepush-#{s8(first)}", out
    assert Enum.any?(log_lines(dir), &(&1 =~ "docs ran on" and &1 =~ clone(dir, "demo", 1)))

    File.write!(Path.join(dir, "active"), "lagrange-prepush-#{s8(first)}\n")
    second = same_tree(dir, "demo", "lane")
    {out, 0} = helper(dir, ["demo", "lane", second])
    assert out =~ "unit lagrange-prepush-#{s8(second)}", out

    seat2 = Enum.filter(log_lines(dir), &(&1 =~ clone(dir, "demo", 2)))
    assert Enum.any?(seat2, &(&1 =~ "docs passed earlier")), Enum.join(log_lines(dir), "\n")
    refute Enum.any?(seat2, &(&1 =~ "docs ran on")), Enum.join(log_lines(dir), "\n")
    assert Enum.all?(seat2, &(&1 =~ "store=#{shared(dir, "demo")}/"))
  end

  @tag scenario: "deployment/FR-410/S2"
  test "two repositories keep their passes apart", %{tmp_dir: dir} do
    demo = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))
    {_, 0} = helper(dir, ["demo", "develop", demo])

    other = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/other.git"))
    {_, 0} = helper(dir, ["other", "develop", other])

    lines = Enum.filter(log_lines(dir), &(&1 =~ clone(dir, "other", 1)))
    assert Enum.any?(lines, &(&1 =~ "docs ran on")), Enum.join(log_lines(dir), "\n")
    assert Enum.all?(lines, &(&1 =~ "store=#{shared(dir, "other")}/"))
  end
end
