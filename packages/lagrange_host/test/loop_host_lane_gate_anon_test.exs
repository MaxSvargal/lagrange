# protects: deployment/FR-12301/S1 to S4, a lane-gate run and the growth still due of the admitted ones are counted at
# the anonymous memory, by a percentile one odd run does not move; deployment/FR-12302/S1 and S2, while a landing waits
# for the host a lane claim of the account's other repositories is refused, for a bounded time; deployment/FR-12307/S1
# to S3, a run cut before its end counts at the fallback of its gate at least, and one the host ended for memory
# is named and is no red
defmodule LagrangeHost.LoopHostLaneGateAnonTest do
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
    [ "$1" = precommit ] && echo "precommit ran"
    [ "$1" = gatehouse.heavy ] && echo "heavy runs $*"
    exit 0
    """,
    "nproc" => ~S|#!/bin/sh
echo "${STUB_CORES:-64}"
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
    --quiet) quiet=1 ;;
  esac
  shift
done
echo "systemd-run $*" >> "$STUB_LOG"
# A unit ended for memory: its shell writes nothing, and systemd-run names the result unless it is quiet.
if [ -n "${STUB_RESULT:-}" ]; then
  if [ -z "${quiet:-}" ]; then echo "Finished with result: $STUB_RESULT" >&2; fi
  exit 1
fi
exec "$@"
|,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    if [ "$1" = --user ] && [ "$2" = show ] && [ "$4" = MemoryCurrent ]; then
      cat "$STUB_UNITS/$6.mem" 2>/dev/null || echo '[not set]'
    fi
    if [ "$1" = --user ] && [ "$2" = show ] && [ "$4" = ControlGroup ]; then
      cat "$STUB_UNITS/$6.cg" 2>/dev/null
    fi
    exit 0
    """
  }

  @mb 1024 * 1024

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

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    File.write!(Path.join(dir, "log"), "")
    File.mkdir_p!(Path.join(dir, "units"))
    %{tmp_dir: dir}
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])
  defp logs(dir), do: Path.join(home(dir), "loops/logs")

  defp started?(dir),
    do:
      dir
      |> Path.join("log")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.any?(&(&1 =~ ~r/^(systemd-run|mix) /))

  defp bundle(dir) do
    path = Path.join(dir, "tree.bundle")
    if File.exists?(path), do: path, else: bundle(dir, path)
  end

  defp bundle(dir, path) do
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp meminfo(dir, available_mb) do
    File.write!(Path.join(dir, "meminfo"), "MemAvailable:   #{available_mb * 1024} kB\n")
  end

  defp rows(dir, rows) do
    File.mkdir_p!(logs(dir))

    File.write!(
      Path.join(logs(dir), "runs.tsv"),
      Enum.map(rows, fn row ->
        {peak, anon, rest} = if tuple_size(row) == 3, do: row, else: Tuple.insert_at(row, 2, "")
        "1764900000\tdemo\tprecommit\tt\t0\t#{peak}\t#{anon}\t10\t20#{rest}\n"
      end)
    )
  end

  defp entry(dir, args, extra \\ [], repo \\ "demo") do
    # A tree that passed is answered from its verdict, so each claim here starts with none.
    logs(dir) |> Path.join("lane-gate-*-green") |> Path.wildcard() |> Enum.each(&File.rm_rf!/1)

    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec "$0" "$@" < "$f"|,
        Path.join(dir, "bin/lagrange-lane-gate"),
        bundle(dir),
        repo | args
      ],
      stderr_to_stdout: true,
      env:
        [
          {"HOME", home(dir)},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"STUB_HOMES", Path.join(dir, "homes")},
          {"STUB_LOG", Path.join(dir, "log")},
          {"STUB_UNITS", Path.join(dir, "units")},
          {"LANE_GATE_POLL_S", "1"},
          {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
          {"LAGRANGE_LANE_GATE_PRESSURE", Path.join(dir, "pressure")},
          {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
          {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "cgroup")},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ] ++ extra
    )
  end

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, "loadavg"), "5.00 5.00 5.00 3/900 1234\n")
    File.write!(Path.join(dir, "pressure"), "some avg10=5.00 avg60=5.00 avg300=5.00 total=1\n")
    meminfo(dir, 9000)
  end

  @tag scenario: "deployment/FR-12301/S1"
  test "a run is counted at its anonymous memory, not at the page cache", %{tmp_dir: dir} do
    rows(dir, List.duplicate({6200, "-"}, 5))
    {out, 75} = entry(dir, [])
    assert out =~ "under the peak 6200 MB of demo precommit plus the reserve 4096 MB", out
    refute started?(dir), out

    rows(dir, List.duplicate({6200, 3300}, 5))
    {out, 0} = entry(dir, [])
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-12301/S2"
  test "one odd run holds no later one off, two do", %{tmp_dir: dir} do
    usual = List.duplicate({6200, 3300}, 3)
    odd = {19_000, 18_369}

    rows(dir, [odd, odd | usual])
    {out, 75} = entry(dir, [])
    assert out =~ "under the peak 18369 MB of demo precommit", out
    refute started?(dir), out

    rows(dir, [odd, {6200, 3300} | usual])
    {out, 0} = entry(dir, [])
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-12301/S2"
  test "one odd run of a kind holds no run of a new gate of it off, two do", %{tmp_dir: dir} do
    File.mkdir_p!(logs(dir))
    gate = "files:test/a_test.exs"

    row = fn {anon, n} ->
      "1764900000\tdemo\tfiles:test/b#{n}_test.exs\tt\t0\t19000\t#{anon}\t10\t20\t0\t0\tfiles\n"
    end

    kind = fn odd ->
      rows = List.duplicate(18_369, odd) ++ List.duplicate(3300, 19 - odd)
      File.write!(Path.join(logs(dir), "runs.tsv"), rows |> Enum.with_index() |> Enum.map(row))
      entry(dir, [gate])
    end

    {out, 75} = kind.(2)
    assert out =~ "under the peak 18369 MB of demo #{gate}", out
    refute started?(dir), out

    {out, _} = kind.(1)
    refute out =~ "under the peak", out
    assert started?(dir), out
  end

  @tag scenario: ["deployment/FR-12307/S1", "deployment/FR-12307/S2"]
  test "a run cut before its end counts at the fallback of its gate at least", %{tmp_dir: dir} do
    cut = fn anon -> {6200, anon, "\t0\t-\tprecommit"} end

    rows(dir, List.duplicate(cut.(3300), 5))
    {out, 75} = entry(dir, [])
    assert out =~ "under the peak 6144 MB of demo precommit", out
    refute started?(dir), out

    rows(dir, List.duplicate({6200, 3300, "\t0\t1\tprecommit"}, 5))
    {out, 75} = entry(dir, [])
    assert out =~ "under the peak 6144 MB of demo precommit", out

    rows(dir, List.duplicate(cut.(7000), 5))
    {out, 75} = entry(dir, [])
    assert out =~ "under the peak 7000 MB of demo precommit", out

    rows(dir, List.duplicate({6200, 3300, "\t0\t0\tprecommit"}, 5))
    {out, 0} = entry(dir, [])
    assert out =~ "precommit ran", out
  end

  @tag scenario: "deployment/FR-12307/S3"
  test "a run the host ended for memory is recorded as one, not as a red", %{tmp_dir: dir} do
    File.mkdir_p!(logs(dir))
    meminfo(dir, 30_000)
    ended = fn result -> entry(dir, [], [{"STUB_RESULT", result}]) end
    {out, 75} = ended.("oom-kill")
    assert out =~ "Finished with result: oom-kill", out

    assert out =~
             ~r/^lane-gate: seat 1 of demo ended for memory, peak (-|\d+) MB, limit the memory of the host; no verdict, run it again$/m,
           out

    refute out =~ "lane-gate: red step", out
    {_, 1} = ended.("timeout")

    # the OOM column of each row
    assert ["1", "-"] ==
             Path.join(logs(dir), "runs.tsv")
             |> File.stream!()
             |> Enum.map(&(&1 |> String.split("\t") |> Enum.at(10)))

    {out, 0} = entry(dir, ["stats", "--since", "2020-01-01"])
    assert out =~ ~r/^precommit: 2 runs, .*, 1 OOM-killed$/m, out
  end

  @tag scenario: "deployment/FR-12301/S4"
  test "the first run of a kind counts as the light runs of its repository", %{tmp_dir: dir} do
    File.mkdir_p!(logs(dir))

    row = fn gate, anon, oom ->
      kind = gate |> String.split(":") |> hd()
      "1764900000\tdemo\t#{gate}\tt\t0\t9000\t#{anon}\t10\t20\t0\t#{oom}\t#{kind}\n"
    end

    # none of these is a light run that ended by itself
    other = [row.("step:suite", 9000, 0), row.("files:test/b_test.exs", 5000, "-")]

    for {[gate | _] = args, whole, peak} <- [
          {["precommit"], 10, 5200},
          {["precommit"], 9, 6144},
          {["prepush", "--grant=orchestrator"], 10, 8192},
          {["files:test/a_test.exs"], 10, 6144}
        ] do
      light = List.duplicate(row.("precommit-step:format", 5200, 0), whole)
      File.write!(Path.join(logs(dir), "runs.tsv"), light ++ other)
      {out, 75} = entry(dir, args)
      assert out =~ "under the peak #{peak} MB of demo #{gate} plus the reserve 4096 MB", out
      refute started?(dir), out
    end
  end

  @tag scenario: "deployment/FR-12301/S3"
  test "an admitted run is still due what its anonymous memory lacks", %{tmp_dir: dir} do
    rows(dir, List.duplicate({6200, 3300}, 5))
    meminfo(dir, 12_000)
    unit = "lagrange-lane-gate-demo-2"
    at = Path.join(logs(dir), "lane-gate-demo-cost/admitted")
    File.mkdir_p!(at)
    File.write!(Path.join(at, "a"), "precommit 0 #{System.pid()} 6000 #{unit}\n")
    File.write!(Path.join([dir, "units", unit <> ".mem"]), "#{5500 * @mb}\n")

    {out, 0} = entry(dir, [])
    assert out =~ "precommit ran", out

    File.write!(Path.join([dir, "units", unit <> ".cg"]), "/run-2\n")
    File.mkdir_p!(Path.join(dir, "cgroup/run-2"))
    stat = "anon #{1000 * @mb}\nfile #{4500 * @mb}\n"
    File.write!(Path.join(dir, "cgroup/run-2/memory.stat"), stat)

    {out, 75} = entry(dir, [])
    assert out =~ "MemAvailable 12000 MB less 5000 MB still due to admitted runs", out
  end

  @tag scenario: ["deployment/FR-12302/S1", "deployment/FR-12302/S2"]
  test "a landing that waits for the host goes before the lanes of other repositories", %{
    tmp_dir: dir
  } do
    conf = Path.join(home(dir), ".config/lagrange/lane-gate-demo.env")
    demo = File.read!(conf)
    other = String.replace(demo, ~r/^LANE_GATE_REPO=.*$/m, "LANE_GATE_REPO=other")
    File.write!(String.replace_suffix(conf, "demo.env", "other.env"), other)
    rows(dir, List.duplicate({14_000, 13_000}, 3))
    meminfo(dir, 12_000)

    for ticket <- [[], ["--ticket=t1"]] do
      land =
        Task.async(fn ->
          entry(dir, ["precommit", "--class=land", "--urgent", "--wait"] ++ ticket)
        end)

      LagrangeTestKit.Within.until(
        fn ->
          logs(dir)
          |> Path.join("lane-gate-demo-land-wait/*")
          |> Path.wildcard()
          |> Enum.any?(&(File.read(&1) |> elem(1) |> to_string() =~ "the host is busy"))
        end,
        timeout: 60_000,
        label: "a landing that waits for the host"
      )

      {out, 75} = entry(dir, ["precommit"], [], "other")
      assert out =~ "a landing of demo waits for the host and goes first", out
      {out, 0} = entry(dir, ["seats"], [], "other")
      assert out =~ "lane-gate: 0 of", out
      {queue, 0} = entry(dir, ["queue"])
      assert [_] = Regex.scan(~r/^wait \d/m, queue)

      {out, 0} = entry(dir, ["precommit"], [{"LANE_GATE_LAND_HOLD_S", "0"}], "other")
      assert out =~ "precommit ran", out

      meminfo(dir, 30_000)
      {out, 0} = Task.await(land, 120_000)
      assert out =~ "this landing check waits for the host", out

      meminfo(dir, 12_000)
      {out, 0} = entry(dir, ["precommit"], [], "other")
      assert out =~ "precommit ran", out
    end
  end
end
