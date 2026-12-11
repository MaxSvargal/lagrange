# protects: deployment/FR-546/S1 to S3, `lagrange-lane-gate REPO` of a row without `assets` keeps and prepares the
# `node_modules` of every directory of a tracked package-lock.json, installs nothing on a second run on the same
# locks, and asks for the browser once
defmodule LagrangeHost.LoopHostLaneGateAssetsDirsTest do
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
    "mix" => ~S"""
    #!/bin/sh
    if [ "$1" = precommit ]; then
      echo "mix precommit node_modules=$(cd apps && ls */assets/node_modules/* 2>/dev/null | tr '\n' ' ')" >> "$STUB_LOG"
    else
      echo "mix $*" >> "$STUB_LOG"
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo 16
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
exit 0
|
  }

  # The browser preparer of deployment/FR-358 as a stub: it installs `node_modules/installed` only when the clone has
  # no node_modules, as `npm ci` runs only then for one lock file, and records each call.
  @browser ~S|#!/bin/sh
if [ -d "$1/node_modules" ]; then
  echo "browser $3 ${5:-full} kept" >> "$STUB_LOG"
else
  mkdir -p "$1/node_modules" && touch "$1/node_modules/installed"
  echo "browser $3 ${5:-full} installed ${1#"$STUB_ROOT"/}" >> "$STUB_LOG"
fi
|

  defp converge(dir, row) do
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
        "lagrange_loop_repos" => [row],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  # A mirror whose tree tracks two asset directories' locks, one naming playwright-core.
  defp seed(dir) do
    seed_mirror(dir)
    work = Path.join(dir, "work")

    for {app, lock} <- [
          {"one", "{}\n"},
          {"two", ~s({"packages": {"node_modules/playwright-core": {}}}\n)}
        ] do
      File.mkdir_p!(Path.join(work, "apps/#{app}/assets"))
      File.write!(Path.join(work, "apps/#{app}/assets/package-lock.json"), lock)
    end

    git(~w(add apps), cd: work)
    git(~w(commit -q -m assets), cd: work)
    git(~w(push -q #{Path.join(dir, "srv/git/demo.git")} develop), cd: work)
  end

  defp bundle(dir, text) do
    lane = Path.join(dir, "lane")
    File.rm_rf!(lane)
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), text)
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    path = Path.join(dir, "tree.bundle")
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp entry(dir, bundle) do
    System.cmd(
      "sh",
      ["-c", ~S|exec "$0" demo < "$1"|, Path.join(dir, "bin/lagrange-lane-gate"), bundle],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_ROOT", dir},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  # The converge installs the real preparer at `lagrange_loop_browser`; each test runs the stub in its place.
  defp stub_browser(dir) do
    path = Path.join(dir, "bin/lagrange-browser")
    File.write!(path, @browser)
    File.chmod!(path, 0o755)
    File.write!(Path.join(dir, "log"), "")
  end

  defp log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  setup_all do
    once(__MODULE__, fn dir ->
      seed(dir)
      row = %{"name" => "demo", "branch" => "develop", "prepush" => true}
      {out, 0} = converge(dir, row)
      %{first_converge: out}
    end)
  end

  setup context, do: copy(context)

  @seat "homes/dev1/lane-gate/demo/"
  @both "one/assets/node_modules/installed two/assets/node_modules/installed "

  @tag scenario: "deployment/FR-546/S1"
  test "every tracked lock's directory is prepared after deps.get and before the gate", %{
    tmp_dir: dir
  } do
    stub_browser(dir)

    assert {out, 0} = entry(dir, bundle(dir, "one\n"))

    assert log(dir) == [
             "mix deps.get",
             "browser lane-gate-demo-1-apps_one_assets --npm-only installed #{@seat}apps/one/assets",
             "browser lane-gate-demo-1 full installed #{@seat}apps/two/assets",
             "mix precommit node_modules=#{@both}"
           ],
           out
  end

  @tag scenario: "deployment/FR-546/S2"
  test "a second run keeps both node_modules and installs nothing", %{tmp_dir: dir} do
    stub_browser(dir)
    assert {out, 0} = entry(dir, bundle(dir, "one\n"))
    File.write!(Path.join(dir, "log"), "")

    assert {out2, 0} = entry(dir, bundle(dir, "two\n"))

    assert log(dir) == [
             "mix deps.get",
             "browser lane-gate-demo-1-apps_one_assets --npm-only kept",
             "browser lane-gate-demo-1 full kept",
             "mix precommit node_modules=#{@both}"
           ],
           out <> out2
  end

  @tag scenario: "deployment/FR-546/S3"
  test "the browser step is asked for once, in the directory whose lock names playwright-core", %{
    tmp_dir: dir
  } do
    stub_browser(dir)
    assert {out, 0} = entry(dir, bundle(dir, "one\n"))

    calls = Enum.filter(log(dir), &String.starts_with?(&1, "browser "))
    assert length(calls) == 2, out
    assert [_] = Enum.filter(calls, &String.contains?(&1, " full "))
    assert [_] = Enum.filter(calls, &String.contains?(&1, "--npm-only"))

    assert Enum.any?(
             calls,
             &(String.contains?(&1, " full ") and String.contains?(&1, "apps/two/assets"))
           )
  end
end
