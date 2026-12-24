# protects: deployment/FR-1619, a lane gate seat fetches once when the checkout's mix.lock is not the one its deps were
# fetched for, a failed fetch ends the run with exit 75 before any gate step, and an unchanged lock fetches nothing;
# a git dependency's checkout that lacks its pin fetches its own origin first (deployment/FR-1619);
# deployment/FR-1620, the first line counts the gl-* run directories at the top of the host's temp directory
defmodule LagrangeHost.LoopHostLaneGateLockTest do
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
    echo "mix $*" >> "$STUB_LOG"
    if [ "$1" = deps.get ]; then
      if [ -e "$STUB_FETCH_FAILS" ]; then
        echo "Resolving Hex dependencies..."
        echo "** (Mix) the hex.pm mirror did not answer"
        exit 1
      fi
      mkdir -p deps
      if [ -e "$STUB_GIT_CHECKOUT" ]; then
        sed -nE 's/^ *"([^"]+)": \{:git, "[^"]*", "([0-9a-f]+)".*/\1 \2/p' mix.lock | while read -r name sha; do
          git -C "deps/$name" checkout -q "$sha" || exit 1
        done || exit 1
      fi
      if [ -e "$STUB_REPAIR" ]; then
        mkdir -p deps/mdex
        printf '{<<"version">>,<<"0.13.5">>}.\n' > deps/mdex/hex_metadata.config
      fi
    fi
    exit 0
    """,
    # The seat-fetch lock is not under test here, and macOS ships no flock.
    "flock" => ~S|#!/bin/sh
exit 0
|,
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
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  # A bundle of the lane's tree over the mirror's tip, with `lock` as its mix.lock.
  defp bundle(dir, name, lock) do
    lane = Path.join(dir, "lane-" <> name)
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), name <> "\n")
    File.write!(Path.join(lane, "mix.lock"), lock)
    git(~w(add edit.txt mix.lock), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    path = Path.join(dir, name <> ".bundle")
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp entry(dir, bundle, env \\ []) do
    System.cmd(
      "sh",
      ["-c", ~S|exec "$0" demo < "$1"|, Path.join(dir, "bin/lagrange-lane-gate"), bundle],
      stderr_to_stdout: true,
      env:
        [
          {"HOME", home(dir)},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"STUB_LOG", Path.join(dir, "log")},
          {"STUB_FETCH_FAILS", Path.join(dir, "fetch_fails")},
          {"STUB_REPAIR", Path.join(dir, "repair")},
          {"STUB_GIT_CHECKOUT", Path.join(dir, "git_checkout")},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ] ++ env
    )
  end

  defp log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp reset_log(dir), do: File.write!(Path.join(dir, "log"), "")

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context, do: copy(context)

  @tag scenario: "deployment/FR-1619/S1"
  test "a failed fetch on a moved lock exits 75 before the gate runs", %{tmp_dir: dir} do
    reset_log(dir)
    assert {first, 0} = entry(dir, bundle(dir, "a", "%{}\n"))
    assert "mix precommit" in log(dir), first

    reset_log(dir)
    File.touch!(Path.join(dir, "fetch_fails"))

    assert {out, 75} = entry(dir, bundle(dir, "b", "%{\"b\": :moved}\n"))

    assert out =~
             ~r/lane-gate: seat \d+ of demo is not ready: \*\* \(Mix\) the hex.pm mirror did not answer/,
           out

    assert "mix deps.get" in log(dir), out
    refute "mix precommit" in log(dir), out
  end

  @tag scenario: "deployment/FR-1619/S2"
  test "an unchanged lock fetches nothing before the gate", %{tmp_dir: dir} do
    reset_log(dir)
    assert {first, 0} = entry(dir, bundle(dir, "a", "%{}\n"))
    assert log(dir) == ["mix deps.get", "mix precommit"], first

    reset_log(dir)

    assert {out, 0} = entry(dir, bundle(dir, "b", "%{}\n"))
    assert log(dir) == ["mix precommit"], out
  end

  @lock "%{\n  \"mdex\": {:hex, :mdex, \"0.13.5\", \"aa\", [:mix], [], \"hexpm\", \"bb\"},\n}\n"

  defp seed_dep(dir, version) do
    deps = Path.join([home(dir), "lane-gate", "demo", "deps", "mdex"])
    File.mkdir_p!(deps)
    File.write!(Path.join(deps, "hex_metadata.config"), ~s|{<<"version">>,<<"#{version}">>}.\n|)
  end

  defp lock_hash(dir) do
    path = Path.join([home(dir), "lane-gate", "demo", "deps", ".lock-hash"])
    with {:ok, hash} <- File.read(path), do: {:ok, String.trim(hash)}
  end

  test "deps that are not the lock's versions are fetched again though the lock hash matches", %{
    tmp_dir: dir
  } do
    reset_log(dir)
    File.write!(Path.join(dir, "repair"), "")
    assert {first, 0} = entry(dir, bundle(dir, "a", @lock))
    seed_dep(dir, "0.15.1")
    assert {:ok, _} = lock_hash(dir)

    reset_log(dir)
    assert {out, 0} = entry(dir, bundle(dir, "b", @lock))
    assert log(dir) == ["mix deps.get", "mix precommit"], first <> out
  end

  test "a Hex dep of the locked version missing a file its metadata lists is replaced whole", %{
    tmp_dir: dir
  } do
    reset_log(dir)
    File.write!(Path.join(dir, "repair"), "")
    assert {_, 0} = entry(dir, bundle(dir, "a", @lock))
    seed_dep(dir, "0.13.5")
    mdex = Path.join([home(dir), "lane-gate", "demo", "deps", "mdex"])

    File.write!(
      Path.join(mdex, "hex_metadata.config"),
      ~s|{<<"version">>,<<"0.13.5">>}.\n{<<"files">>,\n [<<"mix.exs">>,<<"include/a.hrl">>]}.\n|
    )

    File.write!(Path.join(mdex, "mix.exs"), "")
    File.write!(Path.join(mdex, "stale.txt"), "")

    reset_log(dir)
    assert {out, 0} = entry(dir, bundle(dir, "b", @lock))
    assert out =~ "replaces the incomplete deps/mdex", out
    assert log(dir) == ["mix deps.get", "mix precommit"], out
    refute File.exists?(Path.join(mdex, "stale.txt"))
  end

  test "a whole Hex dep whose metadata lists an empty directory is kept, and the gate runs", %{
    tmp_dir: dir
  } do
    reset_log(dir)
    File.write!(Path.join(dir, "repair"), "")
    assert {_, 0} = entry(dir, bundle(dir, "a", @lock))
    seed_dep(dir, "0.13.5")
    mdex = Path.join([home(dir), "lane-gate", "demo", "deps", "mdex"])

    File.write!(
      Path.join(mdex, "hex_metadata.config"),
      ~s|{<<"version">>,<<"0.13.5">>}.\n{<<"files">>,\n [<<"mix.exs">>,<<"priv">>]}.\n|
    )

    File.write!(Path.join(mdex, "mix.exs"), "")

    reset_log(dir)
    assert {out, 0} = entry(dir, bundle(dir, "b", @lock))
    refute out =~ "deps/mdex", out
    assert log(dir) == ["mix precommit"], out
  end

  test "a seat whose deps still differ from the lock after one fetch is not ready", %{
    tmp_dir: dir
  } do
    reset_log(dir)
    File.write!(Path.join(dir, "repair"), "")
    assert {_, 0} = entry(dir, bundle(dir, "a", @lock))
    seed_dep(dir, "0.15.1")

    reset_log(dir)
    File.rm!(Path.join(dir, "repair"))
    assert {out, 75} = entry(dir, bundle(dir, "b", @lock))

    assert out =~ ~r/lane-gate: seat \d+ of demo is not ready: deps differ from mix.lock: mdex/,
           out

    assert log(dir) == ["mix deps.get"], out
    assert lock_hash(dir) == {:error, :enoent}
  end

  # A git dependency's origin and the seat's checkout of it, cloned while the origin held only the first commit;
  # the origin then takes a second, the pin a raised mix.lock names.
  defp seed_git_dep(dir) do
    origin = Path.join(dir, "srv/git/lagrange.git")
    work = Path.join(dir, "lagrange-work")
    git(~w(init -q --bare #{origin}))
    git(~w(init -q -b main #{work}))
    File.write!(Path.join(work, "a.txt"), "a\n")
    git(~w(add a.txt), cd: work)
    git(~w(-c user.name=t -c user.email=t@t commit -q -m a), cd: work)
    git(~w(push -q #{origin} main), cd: work)
    seat_dep = Path.join([home(dir), "lane-gate", "demo", "deps", "lagrange"])
    git(~w(clone -q #{origin} #{seat_dep}))
    File.write!(Path.join(work, "b.txt"), "b\n")
    git(~w(add b.txt), cd: work)
    git(~w(-c user.name=t -c user.email=t@t commit -q -m b), cd: work)
    git(~w(push -q #{origin} main), cd: work)
    {seat_dep, git(~w(rev-parse HEAD), cd: work)}
  end

  test "a git dependency's checkout without the raised pin fetches its origin before the deps fetch",
       %{
         tmp_dir: dir
       } do
    {seat_dep, pin} = seed_git_dep(dir)
    assert {_, 128} = System.cmd("git", ["-C", seat_dep, "cat-file", "-e", pin <> "^{commit}"])
    File.write!(Path.join(dir, "git_checkout"), "")

    lock =
      "%{\n  \"lagrange\": {:git, \"https://example.invalid/lagrange.git\", \"#{pin}\", []},\n}\n"

    reset_log(dir)
    assert {out, 0} = entry(dir, bundle(dir, "a", lock))

    assert out =~
             ~r/lane-gate: seat \d+ of demo fetched deps\/lagrange from its origin for pin #{pin}/,
           out

    assert git(~w(rev-parse HEAD), cd: seat_dep) == pin
    assert log(dir) == ["mix deps.get", "mix precommit"], out
  end

  @tag scenario: "deployment/FR-1620/S1"
  test "the first line ends with the top-level gl-* count and the oldest's age", %{tmp_dir: dir} do
    tmp = Path.join(dir, "host-tmp")
    for name <- ~w(gl-a gl-b gl-c gl-b/gl-nested), do: File.mkdir_p!(Path.join(tmp, name))
    File.mkdir_p!(Path.join(tmp, "other"))
    File.touch!(Path.join(tmp, "gl-a"), System.os_time(:second) - 30 * 3600 - 60)

    assert {out, 0} = entry(dir, bundle(dir, "a", "%{}\n"), [{"TMPDIR", tmp}])

    first = out |> String.split("\n") |> Enum.find(&(&1 =~ "runs tree"))
    assert first && String.ends_with?(first, "; /tmp/gl-*: 3, oldest 30 h"), out
  end
end
