# protects: deployment/FR-430
defmodule LagrangeHost.LoopHostCoverageMapTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stub coverage run records a map commit naming the clone's HEAD, as
  # `mix gatehouse.coverage.record --publish` does, or fails when told to.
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
    echo "mix $* at $(git rev-parse HEAD 2>/dev/null)" >> "$STUB_LOG"
    if [ "$1" = gatehouse.coverage.record ]; then
      while [ -e "$STUB_COVERAGE_HOLD" ]; do sleep 0.1; done
      [ -e "$STUB_COVERAGE_FAIL" ] && { echo "** (Mix) the coverage run failed"; exit 4; }
      head=$(git rev-parse HEAD)
      map=$(git -c user.name=t -c user.email=t@t commit-tree "HEAD^{tree}" -m "coverage of $head")
      git update-ref refs/gatehouse/coverage "$map"
    fi
    exit 0
    """,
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
[ -e "$STUB_COVERAGE_HOLD" ] && { : > "$STUB_COVERAGE_HOLD.up"; { "$@"; rm -f "$STUB_COVERAGE_HOLD.up"; } > /dev/null 2>&1 & exit 0; }
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in is-active) [ -e "$STUB_COVERAGE_HOLD.up" ] && exit 0; exit 3 ;; esac
exit 0
|
  }

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp env(dir) do
    [
      {"HOME", Path.join([dir, "homes", "dev1"])},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_COVERAGE_FAIL", Path.join(dir, "coverage_fails")},
      {"STUB_COVERAGE_HOLD", Path.join(dir, "coverage_holds")},
      {"LAGRANGE_PREPUSH_POLL", "0.1"},
      {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
      {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]
  end

  defp mirror(dir), do: Path.join(dir, "srv/git/demo.git")
  defp work(dir), do: Path.join(dir, "work")
  defp failed(dir), do: Path.join(mirror(dir), "lagrange-coverage-failed")

  defp prove(dir) do
    bin = Path.join(dir, "bin")

    {out, code} =
      System.cmd(
        Path.join(bin, "lagrange-green"),
        ["--all-tiers", mirror(dir), Path.join(bin, "lagrange-prepush")],
        stderr_to_stdout: true,
        env: env(dir)
      )

    # What a failing assertion needs to say why: the proof's marker and the stub calls.
    seen =
      for file <-
            [Path.join(mirror(dir), "lagrange-green-failed"), Path.join(dir, "log")] ++
              Path.wildcard(Path.join(dir, "homes/dev1/loops/logs/prepush-*")),
          {:ok, body} <- [File.read(file)],
          do: "#{file}:\n#{body}"

    {Enum.join([out | seen], "\n"), code}
  end

  # A new tip of main on the mirror, one commit past green.
  defp tip!(dir) do
    File.write!(Path.join(work(dir), "mix.lock"), "%{tip: 1}\n")
    git(~w(commit -qam tip), cd: work(dir))
    tip = git(~w(rev-parse HEAD), cd: work(dir))
    git(["push", "-q", mirror(dir), "#{tip}:refs/heads/main"], cd: work(dir))
    tip
  end

  # A map commit in the mirror under refs/gatehouse/coverage, naming `commit`.
  defp map!(dir, commit) do
    tree = git(["rev-parse", "#{commit}^{tree}"], cd: work(dir))
    map = git(["commit-tree", tree, "-m", "coverage of #{commit}"], cd: work(dir))
    git(["push", "-q", mirror(dir), "#{map}:refs/gatehouse/coverage"], cd: work(dir))
    map
  end

  defp ref(repo, name) do
    case System.cmd("git", ["--git-dir", repo, "rev-parse", "-q", "--verify", name],
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp subject(repo, name),
    do: git(["--git-dir", repo, "log", "-1", "--format=%s", name])

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)

      git(["push", "-q", mirror(dir), "develop:refs/heads/main", "develop:refs/heads/green"],
        cd: work(dir)
      )

      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "loadavg"), "0.50 0.40 0.30 1/100 1234\n")
    File.write!(Path.join(dir, "log"), "")
    %{tmp_dir: dir}
  end

  describe "deployment/FR-430/S1" do
    @describetag scenario: "deployment/FR-430/S1"

    test "a passed whole proof records the map of the tip in the mirror", %{tmp_dir: dir} do
      tip = tip!(dir)
      File.write!(failed(dir), "old\tleft by an earlier night\n")

      {out, 0} = prove(dir)

      assert ref(mirror(dir), "refs/heads/green") == tip, out
      assert subject(mirror(dir), "refs/gatehouse/coverage") == "coverage of #{tip}", out
      refute File.exists?(failed(dir)), out

      calls = dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)
      tiers = Enum.find_index(calls, &(&1 =~ ~r/^mix test\.tiers /))

      record =
        Enum.find_index(calls, &(&1 == "mix gatehouse.coverage.record --publish at #{tip}"))

      assert tiers && record && tiers < record, Enum.join(calls, "\n")
    end
  end

  describe "deployment/FR-430" do
    test "the proof lock is free while the coverage run lasts", %{tmp_dir: dir} do
      tip = tip!(dir)
      hold = Path.join(dir, "coverage_holds")
      File.write!(hold, "")
      on_exit(fn -> File.rm(hold) end)
      nightly = Task.async(fn -> prove(dir) end)
      lock = Path.join(mirror(dir), "lagrange-green.lock.d")

      freed? =
        Enum.any?(1..1500, fn _ ->
          Process.sleep(100)
          ref(mirror(dir), "refs/heads/green") == tip and not File.exists?(lock)
        end)

      File.rm!(hold)
      {out, 0} = Task.await(nightly, 120_000)

      assert freed?, out
      refute File.exists?(failed(dir)), out
    end
  end

  describe "deployment/FR-430/S2" do
    @describetag scenario: "deployment/FR-430/S2"

    test "a failed coverage run moves green, keeps the map and names the tip and the reason",
         %{tmp_dir: dir} do
      first = git(~w(rev-parse develop), cd: work(dir))
      old = map!(dir, first)
      tip = tip!(dir)
      File.write!(Path.join(dir, "coverage_fails"), "")

      {out, code} = prove(dir)

      assert code == 0, out
      assert ref(mirror(dir), "refs/heads/green") == tip, out
      assert ref(mirror(dir), "refs/gatehouse/coverage") == old, out
      assert File.read!(Path.join(mirror(dir), "lagrange-green-full")) == "#{tip}\tpassed\n"
      refute File.exists?(Path.join(mirror(dir), "lagrange-green-failed")), out

      assert File.read!(failed(dir)) =~
               ~r/^#{tip}\tmix gatehouse\.coverage\.record failed with 4; log /
    end
  end

  describe "deployment/FR-430/S3" do
    @describetag scenario: "deployment/FR-430/S3"

    test "a lane gate run fetches the mirror's map into the seat's clone", %{tmp_dir: dir} do
      first = git(~w(rev-parse develop), cd: work(dir))
      map = map!(dir, first)

      lane = Path.join(dir, "lane")
      git(~w(clone -q --branch develop #{mirror(dir)} #{lane}))
      File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
      git(~w(add edit.txt), cd: lane)
      git(~w(commit -qm lane), cd: lane)
      bundle = Path.join(dir, "tree.bundle")
      git(["bundle", "create", bundle, "#{first}..develop"], cd: lane)

      {out, 0} =
        System.cmd(
          "sh",
          ["-c", ~S|exec "$0" demo < "$1"|, Path.join(dir, "bin/lagrange-lane-gate"), bundle],
          stderr_to_stdout: true,
          env: env(dir)
        )

      seat = Path.join([dir, "homes", "dev1", "lane-gate/demo", ".git"])
      assert ref(seat, "refs/gatehouse/coverage") == map, out
    end
  end
end
