# protects: coding-loop/FR-2633, the disk walk skips a seat whose top dir, .git and pack dir are unchanged since its
# kept line, up to a day, walks a changed one again, and a walk stopped midway keeps the seats it measured;
# deployment/FR-2637, the disk walk's unit stops it within the hour; deployment/FR-9393, the disk walk skips its pass
# while another walk holds the host's lock, stops measuring at its deadline or the hour's budget, reprints the last
# line of a seat it did not measure and starts the next pass with the seat measured longest ago;
# only the seconds spent measuring count against that budget.
defmodule LagrangeHost.LoopHostHealthSeatDiskIncrementalTest do
  use ExUnit.Case, async: true

  @moduletag :flock
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @script Path.join(@role, "files/lagrange-health-units")

  @stubs %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:1000:1000:$2:$STUB_HOMES/$2:/bin/sh"
|,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "journalctl" => "#!/bin/sh\nexit 0\n",
    "id" => "#!/bin/sh\necho 1000\n",
    "du" => ~S|#!/bin/sh
echo "du $*" >> "$STUB_DU"
case "$*" in
  *"$STUB_STOP_AT")
    p=$PPID walk=
    while [ "$p" -gt 1 ]; do
      case "$(tr '\0' ' ' < /proc/$p/cmdline)" in *lagrange-health-units*) walk="$walk $p" ;; esac
      p=$(awk '{ print $4 }' /proc/$p/stat)
    done
    kill -KILL $walk
    exit 1
    ;;
  *"$STUB_SLOW")
    printf "$STUB_READ"
    exec sleep 30
    ;;
esac
for c in /usr/bin/du /bin/du; do [ -x "$c" ] && exec "$c" "$@"; done
exit 127
|
  }

  @git_env [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @stubs do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    clone = Path.join(dir, "homes/gate/lane-gate/demo")
    {_, 0} = System.cmd("git", ["init", "-q", "--initial-branch=main", clone], env: @git_env)
    %{bin: bin, clone: clone}
  end

  defp run(dir, bin, extra) do
    System.cmd(@script, ["--disk", Path.join(dir, "units"), "gate"],
      env:
        @git_env ++
          [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_DU", Path.join(dir, "du.log")},
            {"STUB_STOP_AT", "/nowhere"},
            {"STUB_SLOW", "/nowhere"},
            {"LAGRANGE_WALK_LOCK", Path.join(dir, "walk.lock")},
            {"LAGRANGE_ID", Path.join(bin, "id")},
            {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")}
          ] ++ extra,
      stderr_to_stdout: true
    )
  end

  defp walked(dir) do
    case File.read(Path.join(dir, "du.log")) do
      {:ok, log} -> String.split(log, "\n", trim: true)
      _ -> []
    end
  end

  defp lines(dir), do: dir |> Path.join("units/seatdisk-gate.txt") |> File.read!()

  @expired [{"LAGRANGE_SEATDISK_SECONDS", "0"}]

  test "past the hour, a seat unchanged since its kept line is not walked again", %{
    tmp_dir: dir,
    bin: bin
  } do
    {_, 0} = run(dir, bin, @expired)
    first = lines(dir)
    {out, 0} = run(dir, bin, @expired)

    assert length(walked(dir)) == 1, out
    assert lines(dir) == first
  end

  test "a change under the seat's .git walks it again", %{tmp_dir: dir, bin: bin, clone: clone} do
    {_, 0} = run(dir, bin, @expired)
    File.write!(Path.join(clone, ".git/packed-refs"), "")
    {out, 0} = run(dir, bin, @expired)

    assert length(walked(dir)) == 2, out
  end

  test "an unchanged seat is walked again once its line is a day old", %{tmp_dir: dir, bin: bin} do
    day = @expired ++ [{"LAGRANGE_SEATDISK_MAX_SECONDS", "0"}]
    {_, 0} = run(dir, bin, day)
    {out, 0} = run(dir, bin, day)

    assert length(walked(dir)) == 2, out
  end

  test "a walk stopped midway keeps the seats it measured for the next walk", %{
    tmp_dir: dir,
    bin: bin,
    clone: clone
  } do
    late = Path.join(dir, "homes/gate/lane-gate/zz")
    {_, 0} = System.cmd("git", ["init", "-q", "--initial-branch=main", late], env: @git_env)

    {_, stopped} = run(dir, bin, [{"STUB_STOP_AT", late}])
    assert stopped != 0
    {out, 0} = run(dir, bin, [])

    assert Enum.count(walked(dir), &String.ends_with?(&1, clone)) == 1, out
    assert Enum.count(walked(dir), &String.ends_with?(&1, late)) == 2, out
    assert lines(dir) =~ "seat "
  end

  defp second_clone(dir) do
    late = Path.join(dir, "homes/gate/lane-gate/zz")
    {_, 0} = System.cmd("git", ["init", "-q", "--initial-branch=main", late], env: @git_env)
    late
  end

  @tag scenario: "deployment/FR-9393/S1"
  test "a pass skips while another walk holds the host's lock", %{tmp_dir: dir, bin: bin} do
    port =
      Port.open({:spawn_executable, System.find_executable("flock")}, [
        :binary,
        args: [Path.join(dir, "walk.lock"), "sleep", "300"]
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", [to_string(pid)]) end)
    Process.sleep(500)

    {out, 0} = run(dir, bin, [])

    assert out =~ "skipped: another walk holds", out
    assert walked(dir) == []
    refute File.exists?(Path.join(dir, "units/seatdisk-gate.txt"))
  end

  @tag scenario: "deployment/FR-9393/S2"
  test "a pass past its deadline measures one seat and the next pass starts with the one left", %{
    tmp_dir: dir,
    bin: bin,
    clone: clone
  } do
    late = second_clone(dir)
    spent = [{"LAGRANGE_WALK_SECONDS", "0"}]

    {out, 0} = run(dir, bin, spent)
    assert Enum.map(walked(dir), &Path.basename/1) == ["demo"], out
    assert lines(dir) =~ clone

    {out, 0} = run(dir, bin, spent)
    assert Enum.map(walked(dir), &Path.basename/1) == ["demo", "zz"], out
    assert lines(dir) =~ clone and lines(dir) =~ late
  end

  @tag scenario: "deployment/FR-9393/S3"
  test "a seat past its hour that the pass did not reach keeps its last line", %{
    tmp_dir: dir,
    bin: bin,
    clone: clone
  } do
    late = second_clone(dir)
    {_, 0} = run(dir, bin, [{"LAGRANGE_WALK_SECONDS", "0"}])
    {_, 0} = run(dir, bin, [{"LAGRANGE_WALK_SECONDS", "0"}])
    before = walked(dir)

    {out, 0} =
      run(
        dir,
        bin,
        @expired ++ [{"LAGRANGE_SEATDISK_MAX_SECONDS", "0"}, {"LAGRANGE_WALK_HOUR_SECONDS", "0"}]
      )

    assert walked(dir) == before, out
    assert lines(dir) =~ "seat ", out
    assert lines(dir) =~ clone and lines(dir) =~ late
  end

  @tag scenario: "deployment/FR-9393"
  test "a seat whose walk the budget cuts keeps its last line, and with none shows what was read",
       %{tmp_dir: dir, bin: bin, clone: clone} do
    cut = [
      {"STUB_SLOW", clone},
      {"STUB_READ", "4096\\t#{clone}/a\\n3000000000\\t#{clone}/b\\n"},
      {"LAGRANGE_WALK_HOUR_SECONDS", "2"}
    ]

    {out, 0} = run(dir, bin, cut)
    assert lines(dir) == "seat 3000004096 0 #{clone}\n", out
    File.rm!(Path.join(dir, "units/.walk-budget-disk"))

    {_, 0} = run(dir, bin, [])
    whole = lines(dir)
    refute whole =~ "3000004096"
    File.rm!(Path.join(dir, "units/.walk-budget-disk"))

    {out, 0} = run(dir, bin, @expired ++ [{"LAGRANGE_SEATDISK_MAX_SECONDS", "0"} | cut])
    assert length(walked(dir)) == 3
    assert lines(dir) == whole, out
  end

  @tag scenario: "deployment/FR-9393"
  test "a seat of which nothing was read is unread", %{tmp_dir: dir, bin: bin, clone: clone} do
    {out, 0} =
      run(dir, bin, [
        {"STUB_SLOW", clone},
        {"STUB_READ", ""},
        {"LAGRANGE_WALK_HOUR_SECONDS", "2"}
      ])

    assert lines(dir) == "unread #{clone} du gave no total\n", out
  end

  test "a pass that only reprints its lines spends nothing of the hour's budget", %{
    tmp_dir: dir,
    bin: bin
  } do
    {_, 0} = run(dir, bin, [])
    budget = Path.join(dir, "units/.walk-budget-disk")
    [started, _] = budget |> File.read!() |> String.split()
    File.write!(budget, "#{started} 540\n")
    File.write!(Path.join(bin, "stat"), "#!/bin/sh\nsleep 2\nexec /usr/bin/stat \"$@\"\n")
    File.chmod!(Path.join(bin, "stat"), 0o755)

    {out, 0} = run(dir, bin, @expired)
    assert File.read!(budget) == "#{started} 540\n", out
  end

  test "the disk walk's unit stops it within the hour" do
    unit = File.read!(Path.join(@role, "templates/lagrange-health-disk.service.j2"))
    [_, minutes] = Regex.run(~r/^TimeoutStartSec=(\d+)min$/m, unit)
    assert String.to_integer(minutes) < 60
  end
end
