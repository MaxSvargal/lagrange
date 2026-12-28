# protects: every repository row marked prepush gets its own settings file and seat clones, `lagrange-prepush REPO BRANCH SHA` runs in that repository's clone with its settings while the one-argument form keeps the first row (deployment/FR-360/S1), and a seat's `assets:` steps run before `mix prepush`, once per lock file (deployment/FR-360/S2), and a row without `assets` installs and keeps every tracked lock's directory (deployment/FR-546/S4)
defmodule LagrangeHost.LoopHostPrepushReposTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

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
|,
    "npm" => ~S|#!/bin/sh
echo "npm $* in $(pwd)" >> "$STUB_LOG"
mkdir -p node_modules
|,
    "npx" => ~S|#!/bin/sh
echo "npx $* in $(pwd)" >> "$STUB_LOG"
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) exit 0 ;;
  is-active) exit 1 ;;
esac
|
  }

  @rows [
    %{"name" => "demo", "branch" => "develop", "prepush" => true},
    %{"name" => "other", "branch" => "develop", "prepush" => true, "assets" => "assets"},
    %{"name" => "multi", "branch" => "develop", "prepush" => true}
  ]

  defp seed_other(dir) do
    mirror = Path.join(dir, "srv/git/other.git")
    work = Path.join(dir, "work-other")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.mkdir_p!(Path.join(work, "assets"))
    File.write!(Path.join(work, "assets/package-lock.json"), "{}\n")
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add .), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

  defp seed_multi(dir) do
    mirror = Path.join(dir, "srv/git/multi.git")
    work = Path.join(dir, "work-multi")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))

    for {app, lock} <- [
          {"a", ~s({"packages": {"node_modules/playwright-core": {}}}\n)},
          {"b", "{}\n"}
        ] do
      File.mkdir_p!(Path.join(work, "apps/#{app}/assets"))
      File.write!(Path.join(work, "apps/#{app}/assets/package-lock.json"), lock)
    end

    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add .), cd: work)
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
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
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
        {"STUB_LOG", Path.join(dir, "log")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp settings(dir, name), do: Path.join(home(dir), ".config/lagrange/prepush-#{name}.env")

  defp clone(dir, name, seat \\ 1),
    do: Path.join(home(dir), "prepush/#{name}#{if seat == 1, do: "", else: "-#{seat}"}")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp wait_exit(dir, sha),
    do: Path.join(home(dir), "loops/logs/prepush-#{String.slice(sha, 0, 8)}.exit")

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      seed_other(dir)
      seed_multi(dir)
      {out, 0} = converge(dir)
      %{converge_out: out}
    end)
  end

  setup context, do: copy(context)

  describe "deployment/FR-360/S1" do
    @describetag scenario: "deployment/FR-360/S1"

    test "each prepush repository has its own settings file and two seat clones", %{tmp_dir: dir} do
      for name <- ~w(demo other) do
        body = File.read!(settings(dir, name))
        assert body =~ "PREPUSH_REPO=#{name}\n", body
        assert body =~ "PREPUSH_CLONE=#{clone(dir, name)}\n", body
        assert File.dir?(Path.join(clone(dir, name, 1), ".git"))
        assert File.dir?(Path.join(clone(dir, name, 2), ".git"))
      end
    end

    test "a run with a repository first uses that repository's clone and settings", %{
      tmp_dir: dir
    } do
      other = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/other.git"))

      {out, 0} = helper(dir, ["other", "develop", other])
      assert out =~ "unit lagrange-prepush-#{String.slice(other, 0, 8)}", out

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^mix gatehouse.run prepush .*in #{Regex.escape(clone(dir, "other"))}$/)
             ),
             Enum.join(log_lines(dir), "\n")

      assert git(~w(rev-parse HEAD), cd: clone(dir, "other")) == other
    end

    test "the one-argument form keeps the first repository", %{tmp_dir: dir} do
      {_, 0} = helper(dir, ["develop"])

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^mix gatehouse.run prepush .*in #{Regex.escape(clone(dir, "demo"))}$/)
             ),
             Enum.join(log_lines(dir), "\n")
    end
  end

  describe "deployment/FR-360/S2" do
    @describetag scenario: "deployment/FR-360/S2"

    test "a seat without node_modules runs its assets steps before mix prepush, once per lock file",
         %{tmp_dir: dir} do
      other = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/other.git"))
      assets = Path.join(clone(dir, "other"), "assets")

      {_, 0} = helper(dir, ["other", "develop", other])
      lines = log_lines(dir)
      npm = Enum.find_index(lines, &(&1 == "npm ci in #{assets}"))

      browser =
        Enum.find_index(
          lines,
          &(&1 == "npx playwright install chromium chromium-headless-shell in #{assets}")
        )

      gate = Enum.find_index(lines, &(&1 =~ ~r/^mix gatehouse.run prepush .*in /))
      assert npm && browser && gate && npm < browser && browser < gate, Enum.join(lines, "\n")

      File.rm!(wait_exit(dir, other))
      File.write!(Path.join(dir, "log"), "")
      {_, 0} = helper(dir, ["other", "develop", other])
      refute Enum.any?(log_lines(dir), &(&1 =~ "npm ci")), Enum.join(log_lines(dir), "\n")
    end

    test "a repository without assets runs no assets step", %{tmp_dir: dir} do
      {_, 0} = helper(dir, ["demo", "develop"])

      # The converge prepares the loop checkout of a row with assets (`deployment/FR-358`); only the demo row is asked about.
      refute Enum.any?(log_lines(dir), &(&1 =~ ~r/^np[mx] .* in .*\/(loops|prepush)\/demo\b/))
    end
  end

  describe "deployment/FR-546/S4" do
    @describetag scenario: "deployment/FR-546/S4"

    test "a repository without assets installs every tracked lock's directory and keeps its node_modules",
         %{tmp_dir: dir} do
      multi = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/multi.git"))
      a = Path.join(clone(dir, "multi"), "apps/a/assets")
      b = Path.join(clone(dir, "multi"), "apps/b/assets")

      {_, 0} = helper(dir, ["multi", "develop", multi])
      lines = log_lines(dir)
      assert "npm ci in #{a}" in lines, Enum.join(lines, "\n")
      assert "npm ci in #{b}" in lines, Enum.join(lines, "\n")

      File.rm!(wait_exit(dir, multi))
      File.write!(Path.join(dir, "log"), "")
      {_, 0} = helper(dir, ["multi", "develop", multi])

      assert File.dir?(Path.join(a, "node_modules"))
      assert File.dir?(Path.join(b, "node_modules"))
      refute Enum.any?(log_lines(dir), &(&1 =~ "npm ci")), Enum.join(log_lines(dir), "\n")
    end

    test "a read-only tree a cut test run left is removed and the gate runs", %{tmp_dir: dir} do
      multi = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/multi.git"))
      {_, 0} = helper(dir, ["multi", "develop", multi])
      File.rm!(wait_exit(dir, multi))
      File.write!(Path.join(dir, "log"), "")

      tmp = Path.join(clone(dir, "multi"), "apps/a/tmp")
      kept = Path.join(tmp, "cache")
      File.mkdir_p!(kept)
      File.write!(Path.join(kept, "mix.exs"), "")
      File.chmod!(kept, 0o555)
      on_exit(fn -> File.chmod(kept, 0o755) end)

      {_, 0} = helper(dir, ["multi", "develop", multi])
      assert File.read!(wait_exit(dir, multi)) =~ "0"
      refute File.exists?(tmp)

      assert Enum.any?(log_lines(dir), &(&1 =~ "mix gatehouse.run prepush")),
             Enum.join(log_lines(dir), "\n")
    end
  end
end
