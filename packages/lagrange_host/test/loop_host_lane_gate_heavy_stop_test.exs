# protects: deployment/FR-561/S1 to S5, a lane-gate run the entry stops takes its heavy run down before its seat's lock
# goes, a heavy unit whose lane-gate run has ended is reaped at the next claim, and heavy units outside the lane gate or
# of a run that ended by itself are left alone
defmodule LagrangeHost.LoopHostLaneGateHeavyStopTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  # The stubs of loop_host_lane_gate_hangup_test.exs, with a fake heavy queue and fake heavy units:
  # - `mix` prints `Waiting for lock on the build directory` when a live process holds `_build/heavy.lock`, as Mix does
  #   for a held build lock. `mix gatehouse.heavy -- CMD` prints `heavy run H1: queued`, starts the fake unit
  #   `gatehouse-heavy-H1` in a session of its own when STUB_HEAVY_HOLD is 1 (a loop that holds `_build/heavy.lock`, its
  #   environment naming LANE_GATE_EXIT), prints `heavy run H1: running` and runs STUB_GATE. `mix gatehouse.heavy cancel
  #   ID --note TEXT` records `cancel ID lock=yes|no note=TEXT` in STUB_CANCELS, `lock` telling whether seat 1's lock
  #   was there, and stops nothing.
  # - `systemctl --user stop UNIT` kills UNIT's process group and logs whether seat 1's lock was there; `is-active`,
  #   `list-units` and `show -p Environment` read the fake units under STUB_UNITS.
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
    if [ -s _build/heavy.lock ] && kill -0 "$(cat _build/heavy.lock)" 2>/dev/null; then
      echo "Waiting for lock on the build directory (held by process $(cat _build/heavy.lock))"
    fi
    if [ "$1" = gatehouse.heavy ] && [ "$2" = cancel ]; then
      lock=no; [ -d "$STUB_LOCKS/lane-gate-demo-1.lock" ] && lock=yes
      echo "cancel $3 lock=$lock note=$5" >> "$STUB_CANCELS"
      exit 0
    fi
    if [ "$1" = gatehouse.heavy ] && [ "$2" = -- ]; then
      echo "heavy run H1: queued" >&2
      if [ "${STUB_HEAVY_HOLD:-0}" = 1 ]; then
        mkdir -p _build
        echo "LANE_GATE_EXIT=$LANE_GATE_EXIT" > "$STUB_UNITS/gatehouse-heavy-H1.env"
        setsid sh -c 'echo $$ > "$1"; while :; do sleep 0.2; done' sh "$PWD/_build/heavy.lock" \
          > /dev/null 2>&1 < /dev/null &
        echo "$!" > "$STUB_UNITS/gatehouse-heavy-H1.pid"
      fi
      echo "heavy run H1: running" >&2
      . "$STUB_GATE"
    fi
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-16}"
|,
    "systemd-run" => ~S|#!/bin/bash
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
echo "systemd-run unit=$unit" >> "$STUB_LOG"
set -m
"$@" &
pid=$!
echo "$pid" > "$STUB_UNITS/$unit.pid"
wait "$pid" 2>/dev/null
code=$?
rm -f "$STUB_UNITS/$unit.pid"
exit "$code"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    [ "$1" = --user ] && shift
    alive() { [ -r "$STUB_UNITS/$1.pid" ] && kill -0 "$(cat "$STUB_UNITS/$1.pid")" 2>/dev/null; }
    case "$1" in
      stop)
        u="${2%.service}"
        lock=no; [ -d "$STUB_LOCKS/lane-gate-demo-1.lock" ] && lock=yes
        echo "systemctl --user stop $u lock=$lock" >> "$STUB_LOG"
        if [ -r "$STUB_UNITS/$u.pid" ]; then
          pid=$(cat "$STUB_UNITS/$u.pid")
          kill -TERM -"$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
          i=0
          while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
          case "$u" in gatehouse-heavy-*) rm -f "$STUB_UNITS/$u.pid" ;; esac
        fi
        ;;
      is-active)
        for u; do :; done
        alive "${u%.service}"
        exit $?
        ;;
      list-units)
        for f in "$STUB_UNITS"/gatehouse-heavy-*.pid; do
          [ -e "$f" ] || continue
          u=$(basename "$f" .pid)
          alive "$u" && echo "$u.service loaded active running fake heavy run"
        done
        ;;
      show)
        for u; do :; done
        printf 'Environment=%s\n' "$(cat "$STUB_UNITS/${u%.service}.env" 2>/dev/null)"
        ;;
      *) echo "systemctl --user $*" >> "$STUB_LOG" ;;
    esac
    exit 0
    """
  }

  @owner %{"name" => "dev1"}
  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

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
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => @owner
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp lock(dir, n), do: Path.join(logs(dir), "lane-gate-demo-#{n}.lock")
  defp units(dir), do: Path.join(dir, "units")

  defp log_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp cancels(dir) do
    case File.read(Path.join(dir, "cancels")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp heavy_stops(dir, id),
    do:
      Enum.filter(
        log_lines(dir),
        &String.starts_with?(&1, "systemctl --user stop gatehouse-heavy-#{id} ")
      )

  defp alive?(pid), do: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

  defp unit_pid(dir, id) do
    case File.read(Path.join(units(dir), "gatehouse-heavy-#{id}.pid")) do
      {:ok, pid} -> String.trim(pid)
      {:error, _} -> nil
    end
  end

  # The role's settings without its wall times and orphan time, so each scenario sets its own.
  defp timeless_settings(dir) do
    kept =
      Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
      |> File.read!()
      |> String.split("\n")
      |> Enum.reject(&(&1 =~ ~r/^LANE_GATE_(MAX_S_[A-Z]+|ORPHAN_S)=/))

    File.write!(Path.join(dir, "lane-gate-demo.env"), Enum.join(kept, "\n"))
  end

  defp env(dir, extra) do
    extra ++
      [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_UNITS", units(dir)},
        {"STUB_LOCKS", logs(dir)},
        {"STUB_CANCELS", Path.join(dir, "cancels")},
        {"STUB_GATE", Path.join(dir, "gate.sh")},
        {"LANE_GATE_POLL_S", "1"},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
  end

  defp entry(dir, bundle, extra, args) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" demo "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle | args
      ],
      stderr_to_stdout: true,
      env: env(dir, extra)
    )
  end

  defp lane_bundle(dir) do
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
    bundle
  end

  defp gate(dir, body), do: File.write!(Path.join(dir, "gate.sh"), body)

  # A fake heavy unit `id`, a live loop in a session of its own, whose environment is `environment`.
  defp fake_unit(dir, id, environment) do
    File.write!(Path.join(units(dir), "gatehouse-heavy-#{id}.env"), environment)

    {pid, 0} =
      System.cmd("sh", [
        "-c",
        ~S|setsid sh -c 'while :; do sleep 0.2; done' > /dev/null 2>&1 < /dev/null & echo $!|
      ])

    pid = String.trim(pid)
    File.write!(Path.join(units(dir), "gatehouse-heavy-#{id}.pid"), pid)
    on_exit(fn -> System.cmd("kill", ["-9", pid], stderr_to_stdout: true) end)
    pid
  end

  # Kills every fake heavy unit left, so no loop outlives its test.
  defp kill_units(dir) do
    for f <- Path.wildcard(Path.join(units(dir), "gatehouse-heavy-*.pid")),
        {:ok, text} <- [File.read(f)],
        {pid, ""} when pid > 1 <- [Integer.parse(String.trim(text))],
        do: System.cmd("kill", ["-9", Integer.to_string(pid)], stderr_to_stdout: true)
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_out, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "loadavg"), "0.50 0.40 0.30 1/100 1234\n")
    File.write!(Path.join(dir, "log"), "")
    timeless_settings(dir)
    File.mkdir_p!(units(dir))
    on_exit(fn -> kill_units(dir) end)
    %{tmp_dir: dir}
  end

  describe "deployment/FR-561/S1" do
    @describetag scenario: "deployment/FR-561/S1"

    test "a run stopped at its wall time cancels and stops its heavy run before the lock goes", %{
      tmp_dir: dir
    } do
      bundle = lane_bundle(dir)
      gate(dir, "while :; do sleep 0.2; done\n")

      {out, 124} =
        entry(dir, bundle, [{"LANE_GATE_MAX_S_HEAVY", "2"}, {"STUB_HEAVY_HOLD", "1"}], [
          "prepush",
          "--grant=loop-train"
        ])

      assert cancels(dir) == [
               "cancel H1 lock=yes note=lane-gate seat 1 of demo stopped: ran over its wall time of 2 s"
             ],
             out

      refute unit_pid(dir, "H1"), out
      last = File.read!(Path.join(logs(dir), "lane-gate-demo-1.last.log"))

      assert last
             |> String.trim_trailing()
             |> String.ends_with?("lane-gate: seat 1 of demo stopped heavy run H1"),
             last

      refute File.exists?(lock(dir, 1))

      gate(dir, "echo 'gate ran'\n")
      {next, 0} = entry(dir, bundle, [], ["prepush", "--grant=loop-train"])
      assert next =~ "gate ran", next
      refute next =~ "Waiting for lock on the build directory", next
    end
  end

  describe "deployment/FR-561/S2" do
    @describetag scenario: "deployment/FR-561/S2"

    test "a gone client stops the heavy run too, before the seat's lock is removed", %{
      tmp_dir: dir
    } do
      bundle = lane_bundle(dir)
      gate(dir, "while :; do echo tick; sleep 0.2; done\n")

      # The client reads until the run is admitted and goes; the entry's next write to it fails.
      script = ~S"""
      { "$ENTRY" demo prepush --grant=loop-train < "$BUNDLE"; echo $? > "$D/a.code"; } 2>&1 |
        while IFS= read -r line; do case "$line" in *"heavy run H1: running"*) exit 0 ;; esac; done
      cat "$D/a.code"
      """

      {code, 0} =
        System.cmd("bash", ["-c", script],
          stderr_to_stdout: true,
          env:
            env(dir, [{"LANE_GATE_ORPHAN_S", "0"}, {"STUB_HEAVY_HOLD", "1"}]) ++
              [
                {"D", dir},
                {"BUNDLE", bundle},
                {"ENTRY", Path.join(dir, "bin/lagrange-lane-gate")}
              ]
        )

      assert String.trim(code) == "129", code

      assert cancels(dir) == [
               "cancel H1 lock=yes note=lane-gate seat 1 of demo stopped: its client is gone"
             ]

      assert heavy_stops(dir, "H1") == ["systemctl --user stop gatehouse-heavy-H1 lock=yes"]
      refute unit_pid(dir, "H1")
      refute File.exists?(lock(dir, 1))
    end
  end

  describe "deployment/FR-561/S3" do
    @describetag scenario: "deployment/FR-561/S3"

    test "a heavy unit of an ended run is reaped at the next claim and one of a live run is not",
         %{
           tmp_dir: dir
         } do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")
      h2 = fake_unit(dir, "H2", "LANE_GATE_EXIT=#{lock(dir, 1)}/exit")
      h3 = fake_unit(dir, "H3", "LANE_GATE_EXIT=#{lock(dir, 2)}/exit")
      File.mkdir_p!(lock(dir, 2))
      File.write!(Path.join(lock(dir, 2), "pid"), System.pid() <> "\n")
      File.write!(Path.join(lock(dir, 2), "heavy"), "H3\n")

      {out, 0} = entry(dir, bundle, [], [])

      assert cancels(dir) == ["cancel H2 lock=no note=its lane-gate run has ended"], out
      refute alive?(h2)
      assert alive?(h3)
      assert heavy_stops(dir, "H3") == []
      log = File.read!(Path.join(logs(dir), "lane-gate-demo.log"))
      assert log =~ "heavy run H2", log
      refute log =~ "H3", log
    end
  end

  describe "deployment/FR-561/S4" do
    @describetag scenario: "deployment/FR-561/S4"

    test "a heavy unit with no LANE_GATE_EXIT is never reaped", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)
      gate(dir, "echo 'gate ran'\n")
      h4 = fake_unit(dir, "H4", "GATEHOUSE_LOCAL_ONLY=1")

      {_out, 0} = entry(dir, bundle, [], [])

      assert cancels(dir) == []
      assert heavy_stops(dir, "H4") == []
      assert alive?(h4)
    end
  end

  describe "deployment/FR-561/S5" do
    @describetag scenario: "deployment/FR-561/S5"

    test "a run that ends by itself cancels nothing", %{tmp_dir: dir} do
      bundle = lane_bundle(dir)

      # The gate ends after its heavy run ended.
      gate(dir, ~S"""
      sleep 2
      kill "$(cat "$STUB_UNITS/gatehouse-heavy-H1.pid")"
      rm -f "$STUB_UNITS/gatehouse-heavy-H1.pid"
      exit 0
      """)

      {out, 0} = entry(dir, bundle, [{"STUB_HEAVY_HOLD", "1"}], ["prepush", "--grant=loop-train"])

      assert cancels(dir) == [], out
      assert heavy_stops(dir, "H1") == [], out
    end
  end
end
