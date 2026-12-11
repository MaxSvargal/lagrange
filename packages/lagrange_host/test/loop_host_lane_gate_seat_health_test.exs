# protects: deployment/FR-2028/S1 to S4, each lane-gate run leaves a seat log row and a red seat is suspect when the
# same tree passed on another seat or its log shows a dependency option error; deployment/FR-1933/S1 to S4, a suspect
# seat is healed under its lock, its test builds only, and the bundle reruns once on another seat; deployment/FR-1934/S1,
# `seat-health` reads divergence events and minutes per seat from the seat log
defmodule LagrangeHost.LoopHostLaneGateSeatHealthTest do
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
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    if [ "$1" = precommit ]; then
      case "$(pwd)" in */demo-2) red="$STUB_DIR/seat2_red" ;; *) red="$STUB_DIR/seat1_red" ;; esac
      [ -e "$red" ] && { cat "$red"; exit 1; }
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo 16
|,
    "rm" => ~S|#!/bin/sh
case "$*" in
  *demo-2/_build/test*)
    if [ -d "$STUB_LOCK2" ]; then echo held >> "$STUB_DIR/heal_lock"; else echo free >> "$STUB_DIR/heal_lock"; fi ;;
esac
exec /bin/rm "$@"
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
        "lagrange_loop_lane_gate_land_seats" => 0,
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp seat(dir, n),
    do: Path.join(home(dir), if(n == 1, do: "lane-gate/demo", else: "lane-gate/demo-#{n}"))

  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp seat_log(dir), do: Path.join(logs(dir), "lane-gate-demo-seats.log")

  defp rows(dir) do
    case File.read(seat_log(dir)) do
      {:ok, body} -> body |> String.split("\n", trim: true) |> Enum.map(&String.split(&1, "\t"))
      _ -> []
    end
  end

  defp precommits(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.starts_with?(&1, "mix precommit in "))
  end

  defp entry(dir, bundle, args \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle | args
      ],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_DIR", dir},
        {"STUB_LOCK2", Path.join(logs(dir), "lane-gate-demo-2.lock")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  # A lane tree bundled over the mirror's develop, with seat 1 moved off that base so the claim takes seat 2 first.
  defp on_seat_2(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{mirror} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    bundle = Path.join(dir, "tree.bundle")
    git(["bundle", "create", bundle, "#{base}..refs/lane-gate/t"], cd: lane)

    git(~w(-c user.name=t -c user.email=t@l commit -q --allow-empty -m elsewhere),
      cd: seat(dir, 1)
    )

    %{bundle: bundle, tree: tree}
  end

  defp row!(dir, fields) do
    File.mkdir_p!(logs(dir))
    File.write!(seat_log(dir), Enum.join(fields, "\t") <> "\n", [:append])
  end

  defp red!(dir, n, text), do: File.write!(Path.join(dir, "seat#{n}_red"), text)

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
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

  describe "deployment/FR-2028/S1" do
    @describetag scenario: "deployment/FR-2028/S1"

    test "each run leaves one row naming its seat", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = on_seat_2(dir)
      red!(dir, 2, "precommit: 1 failed, 0 skipped: gettext\n")

      {out, 1} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo runs tree #{tree}", out
      assert [[_time, "2", "precommit", ^tree, "1", "gettext", ""]] = rows(dir)
    end
  end

  describe "deployment/FR-2028/S2" do
    @describetag scenario: "deployment/FR-2028/S2"

    test "the same tree green elsewhere makes the seat suspect", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = on_seat_2(dir)
      row!(dir, ["2026-12-09T03:00:00Z", "1", "precommit", tree, "0", "", ""])
      red!(dir, 2, "precommit: 2 failed, 0 skipped: gettext, credo\n")

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo diverged on gettext", out
      assert [_, "2", "precommit", ^tree, "1", "gettext,credo", "suspect"] = Enum.at(rows(dir), 1)
    end
  end

  describe "deployment/FR-2028/S3" do
    @describetag scenario: "deployment/FR-2028/S3"

    test "a dependency option error makes the seat suspect", %{tmp_dir: dir} do
      %{bundle: bundle} = on_seat_2(dir)
      red!(dir, 2, "** (ArgumentError) required :repo option not found, received options: []\n")

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo diverged on", out
      assert [_, "2", "precommit", _, "1", "", "suspect"] = hd(rows(dir))
    end
  end

  describe "deployment/FR-2028/S4" do
    @describetag scenario: "deployment/FR-2028/S4"

    test "a red on every seat is no divergence", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = on_seat_2(dir)
      row!(dir, ["2026-12-09T03:00:00Z", "1", "precommit", tree, "1", "credo", ""])
      row!(dir, ["2026-12-09T03:05:00Z", "2", "precommit", tree, "0", "", ""])
      red!(dir, 2, "precommit: 1 failed, 0 skipped: credo\n")

      {out, 1} = entry(dir, bundle)

      refute out =~ "diverged", out
      assert [_] = precommits(dir)
      assert [_, "2", "precommit", ^tree, "1", "credo", ""] = List.last(rows(dir))
    end
  end

  describe "deployment/FR-1933/S1" do
    @describetag scenario: "deployment/FR-1933/S1"

    test "a diverged seat is healed and the verdict comes from another seat", %{tmp_dir: dir} do
      %{bundle: bundle, tree: tree} = on_seat_2(dir)
      row!(dir, ["2026-12-09T03:00:00Z", "1", "precommit", tree, "0", "", ""])
      red!(dir, 2, "precommit: 1 failed, 0 skipped: gettext\n")

      {out, 0} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo diverged on gettext; healed; rerun on seat 1\n",
             out

      assert out =~ "lane-gate: seat 1 of demo runs tree #{tree}", out
      assert [_, _] = precommits(dir)
      assert List.last(precommits(dir)) =~ "in #{seat(dir, 1)}"
      assert Enum.any?(rows(dir), &match?([_, "2", _, _, _, _, "healed"], &1))
      last = Path.join(logs(dir), "lane-gate-demo-1.last.log")
      assert File.read!(last) =~ "diverged on gettext; healed; rerun on seat 1"
    end
  end

  describe "deployment/FR-1933/S2" do
    @describetag scenario: "deployment/FR-1933/S2"

    test "the heal removes the test builds only", %{tmp_dir: dir} do
      %{bundle: bundle} = on_seat_2(dir)
      red!(dir, 2, "** (ArgumentError) required :repo option not found\n")

      kept =
        for p <- ["deps/a/mix.exs", "_build/dev/lib/a.beam", "packages/a/_build/dev/b.beam"],
            do: Path.join(seat(dir, 2), p)

      gone =
        for p <- ["_build/test/lib/a.beam", "packages/a/_build/test/b.beam"],
            do: Path.join(seat(dir, 2), p)

      other = Path.join(seat(dir, 1), "_build/test/lib/a.beam")

      for f <- kept ++ gone ++ [other] do
        File.mkdir_p!(Path.dirname(f))
        File.write!(f, "x")
      end

      {_out, 0} = entry(dir, bundle)

      for f <- kept ++ [other], do: assert(File.exists?(f), f)
      refute File.exists?(Path.join(seat(dir, 2), "_build/test"))
      refute File.exists?(Path.join(seat(dir, 2), "packages/a/_build/test"))
    end
  end

  describe "deployment/FR-1933/S3" do
    @describetag scenario: "deployment/FR-1933/S3"

    test "a quarantined seat takes no run until its heal ended", %{tmp_dir: dir} do
      %{bundle: bundle} = on_seat_2(dir)
      red!(dir, 2, "** (ArgumentError) required :repo option not found\n")

      {out, 0} = entry(dir, bundle)

      assert File.read!(Path.join(dir, "heal_lock")) == "held\n", out
      assert Enum.all?(tl(precommits(dir)), &(&1 =~ "in #{seat(dir, 1)}")), out
      refute File.exists?(Path.join(logs(dir), "lane-gate-demo-2.lock"))
    end
  end

  describe "deployment/FR-1933/S4" do
    @describetag scenario: "deployment/FR-1933/S4"

    test "one rerun only", %{tmp_dir: dir} do
      %{bundle: bundle} = on_seat_2(dir)
      dependency = "precommit: 1 failed, 0 skipped: compile\nrequired :repo option not found\n"
      red!(dir, 2, dependency)
      red!(dir, 1, dependency)
      File.mkdir_p!(Path.join(seat(dir, 2), "_build/test"))

      {out, 1} = entry(dir, bundle)

      assert out =~ "lane-gate: seat 2 of demo diverged on compile; healed; rerun on seat 1", out
      assert [seat_2, seat_1] = precommits(dir)
      assert seat_2 =~ "in #{seat(dir, 2)}"
      assert seat_1 =~ "in #{seat(dir, 1)}"
      refute File.exists?(Path.join(seat(dir, 2), "_build/test"))
    end
  end

  describe "deployment/FR-1934/S1" do
    @describetag scenario: "deployment/FR-1934/S1"

    test "events and minutes per seat", %{tmp_dir: dir} do
      day = Date.utc_today() |> Date.to_iso8601()
      row!(dir, ["#{day}T03:40:00Z", "1", "precommit", "t1", "0", "", ""])
      row!(dir, ["#{day}T03:47:00Z", "2", "precommit", "t1", "1", "gettext", "suspect"])
      row!(dir, ["#{day}T03:55:00Z", "2", "precommit", "t1", "1", "gettext", "healed"])
      row!(dir, ["#{day}T04:30:00Z", "2", "precommit", "t2", "0", "", ""])

      {out, 0} = entry(dir, "/dev/null", ["seat-health"])

      assert out =~ "lane-gate: seat 1 of demo: 0 divergence events in the last 7 days\n", out

      assert out =~
               "lane-gate: seat 2 of demo: 1 divergence event in the last 7 days; " <>
                 "minutes from the first suspect red to the heal: 8\n",
             out

      assert Path.wildcard(Path.join(logs(dir), "lane-gate-demo-*.lock")) == []
    end
  end
end
