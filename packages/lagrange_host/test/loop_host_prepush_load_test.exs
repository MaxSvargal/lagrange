# protects: deployment/FR-395
defmodule LagrangeHost.LoopHostPrepushLoadTest do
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
    case "$1" in
      deps.get|prepush|gatehouse.run) echo "step mix $*" ;;
    esac
    case "$1" in
      prepush|gatehouse.run) [ -z "$STUB_END_LOAD" ] || printf '%s\n' "$STUB_END_LOAD" > "$LAGRANGE_PREPUSH_LOADAVG" ;;
    esac
    """,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --slice=*) slice=${1#--slice=} ;;
  esac
  shift
done
echo "systemd-run unit=$unit in $(pwd) slice=$slice" >> "$STUB_LOG"
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) exit 0 ;;
  is-active) exit 1 ;;
esac
|
  }

  # The wait's own sleep, on the unit's PATH only: each poll moves the next reading of `STUB_LOADS` into the reader
  # file and returns at once, so a test counts polls, not seconds.
  @sleep ~S|#!/bin/sh
echo "slept $1" >> "$STUB_LOG"
if [ -s "$STUB_LOADS" ]; then
  head -n 1 "$STUB_LOADS" > "$LAGRANGE_PREPUSH_LOADAVG"
  sed 1d "$STUB_LOADS" > "$STUB_LOADS.next" && mv "$STUB_LOADS.next" "$STUB_LOADS"
fi
|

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
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp settings(dir), do: Path.join(home(dir), ".config/lagrange/prepush.env")
  defp logs(dir), do: Path.join(home(dir), "loops/logs")
  defp reader(dir), do: Path.join(dir, "loadavg")

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    sleep_bin = Path.join(dir, "loadbin")
    File.mkdir_p!(sleep_bin)
    File.write!(Path.join(sleep_bin, "sleep"), @sleep)
    File.chmod!(Path.join(sleep_bin, "sleep"), 0o755)
    sha = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))
    %{tmp_dir: dir, short: String.slice(sha, 0, 8)}
  end

  # A start with the settings' `lines` appended, the first reading in the reader file and the later ones in
  # `STUB_LOADS`, one per poll; `extra` adds to the environment.
  defp start(dir, lines, readings, extra \\ []) do
    File.write!(settings(dir), Enum.map(lines, &(&1 <> "\n")), [:append])

    case readings do
      [first | rest] ->
        File.write!(reader(dir), first <> "\n")
        File.write!(Path.join(dir, "loads"), Enum.map(rest, &(&1 <> "\n")))

      [] ->
        :ok
    end

    defaults = [
      {"HOME", home(dir)},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_HOMES", Path.join(dir, "homes")},
      {"STUB_LOG", Path.join(dir, "log")},
      {"STUB_LOADS", Path.join(dir, "loads")},
      {"LAGRANGE_PREPUSH_POLL", "30"},
      {"LAGRANGE_PREPUSH_LOADAVG", reader(dir)},
      {"PATH",
       Path.join(dir, "loadbin") <> ":" <> Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
    ]

    System.cmd(Path.join(dir, "bin/lagrange-prepush"), ["develop"],
      stderr_to_stdout: true,
      env: extra ++ Enum.reject(defaults, fn {key, _} -> List.keymember?(extra, key, 0) end)
    )
  end

  defp run_log(dir, short),
    do: dir |> logs() |> Path.join("prepush-#{short}.log") |> File.read!() |> String.split("\n")

  defp stub_lines(dir),
    do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  defp index(lines, pattern), do: Enum.find_index(lines, &(&1 =~ pattern))

  @tag scenario: "deployment/FR-395/S1"
  test "a loaded host delays the start until the 5-minute load is under the threshold",
       %{tmp_dir: dir, short: short} do
    readings = ["3 40 7 1/100 999", "3 40 7 1/100 999", "30 12 30 1/100 999"]
    {out, 0} = start(dir, ["PREPUSH_START_LOAD=16"], readings)

    log = run_log(dir, short)
    waiting = index(log, ~r/^waiting: load 40 over 16$/)
    started = index(log, ~r/^load start 12$/)
    assert waiting && started && waiting < started, out <> Enum.join(log, "\n")

    lines = stub_lines(dir)
    polls = for {line, i} <- Enum.with_index(lines), line =~ ~r/^slept /, do: i
    assert length(polls) == 2, Enum.join(lines, "\n")
    first_step = index(lines, ~r/^mix (deps\.get|prepush|gatehouse\.run prepush)/)
    assert first_step && first_step > List.last(polls), Enum.join(lines, "\n")
  end

  @tag scenario: "deployment/FR-395/S2"
  test "a quiet host starts at once and logs both loads", %{tmp_dir: dir, short: short} do
    {out, 0} =
      start(dir, ["PREPUSH_START_LOAD=16"], ["8 5 8 1/100 999"], [
        {"STUB_END_LOAD", "1 9 1 1/100 999"}
      ])

    log = run_log(dir, short)
    started = index(log, ~r/^load start 5$/)
    steps = for {line, i} <- Enum.with_index(log), line =~ ~r/^step /, do: i
    ended = index(log, ~r/^load end 9$/)

    assert started && steps != [] && ended, out <> Enum.join(log, "\n")
    assert started < hd(steps) and ended > List.last(steps), Enum.join(log, "\n")
    refute Enum.any?(stub_lines(dir), &(&1 =~ ~r/^slept /))
  end

  @tag scenario: "deployment/FR-395/S3"
  test "the wait is bounded", %{tmp_dir: dir, short: short} do
    {out, 0} = start(dir, ["PREPUSH_START_LOAD=16", "PREPUSH_START_WAIT=1"], ["1 40 1 1/100 999"])

    log = run_log(dir, short)
    assert "started over load 40" in log, out <> Enum.join(log, "\n")
    assert index(log, ~r/^started over load 40$/) < index(log, ~r/^step /), Enum.join(log, "\n")

    polls = Enum.count(stub_lines(dir), &(&1 =~ ~r/^slept 30$/))
    assert polls == 2, "one minute at 30 s polls is two polls, got #{polls}"
  end

  @tag scenario: "deployment/FR-395/S4"
  test "an unreadable load does not hold the run", %{tmp_dir: dir, short: short} do
    {out, 0} =
      start(dir, ["PREPUSH_START_LOAD=16"], [], [
        {"LAGRANGE_PREPUSH_LOADAVG", Path.join(dir, "no-such-loadavg")}
      ])

    log = run_log(dir, short)
    assert "load start unknown" in log, out <> Enum.join(log, "\n")
    assert "load end unknown" in log, Enum.join(log, "\n")
    refute Enum.any?(stub_lines(dir), &(&1 =~ ~r/^slept /))
  end
end
