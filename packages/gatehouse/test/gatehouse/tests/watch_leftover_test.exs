defmodule Gatehouse.Tests.WatchLeftoverTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Watch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # A VM that opens a port on `sh -c COMMAND` in a session of its own, writes
  # the port's pid, lasts past one sample of Watch and exits without closing it.
  # With a fourth argument `end` it kills the port's group before it exits.
  @leaver ~S"""
  [command, ms, pid_file | finish] = System.argv()

  port =
    Port.open({:spawn_executable, System.find_executable("perl")},
      args: ["-MPOSIX", "-e", "POSIX::setsid(); exec @ARGV", "sh", "-c", command]
    )

  {:os_pid, pid} = Port.info(port, :os_pid)
  File.write!(pid_file, Integer.to_string(pid))
  Process.sleep(String.to_integer(ms))

  if finish == ["end"],
    do: System.cmd("sh", ["-c", ~S(kill -s KILL -- "-$0"), Integer.to_string(pid)])

  System.halt(0)
  """

  setup %{tmp_dir: tmp} do
    script = Path.join(tmp, "leaver.exs")
    File.write!(script, @leaver)
    pid_file = Path.join(tmp, "leaver.pid")
    on_exit(fn -> end_group(pid_file) end)
    %{script: script, pid_file: pid_file}
  end

  defp end_group(pid_file) do
    with {:ok, text} <- File.read(pid_file),
         {pid, ""} when pid > 1 <- Integer.parse(String.trim(text)) do
      Gatehouse.Signal.group(pid, "KILL")
    end
  end

  defp run_leaver(%{tmp_dir: tmp, script: script, pid_file: pid_file}, command) do
    log = Path.join(tmp, "lane.log")
    marker = "watch-leftover-#{System.unique_integer([:positive])}"
    test = self()

    Watch.cmd(
      [
        "/bin/sh",
        "-c",
        ~S(exec "$@" >"$0" 2>&1),
        log,
        "elixir",
        script,
        command,
        "2500",
        pid_file
      ],
      cd: tmp,
      env: [{"GATEHOUSE_LANE_RUN", marker}],
      leftovers: &send(test, {:leftovers, &1})
    )
  end

  defp running?(fun), do: Enum.any?(Watch.processes(), fn {pid, row} -> fun.(pid, row) end)

  @tag scenario: "testing/FR-1522/S1"
  test "a test's port child in a session of its own is ended", %{tmp_dir: tmp} = context do
    tag = "tick-#{System.unique_integer([:positive])}"
    loop = "trap 'echo term > term; exit 0' TERM; while :; do echo #{tag}; sleep 0.2; done"

    assert {0, _peak, :ok} = run_leaver(context, loop)

    refute running?(fn _pid, %{command: command} -> command =~ tag end)
    assert File.read!(Path.join(tmp, "term")) =~ ~r/^term$/m
    assert_received {:leftovers, [_ | _] = left}
    assert Enum.any?(left, &(&1.command =~ tag))
  end

  @tag scenario: "testing/FR-1522/S2"
  test "a leftover with its environment cleared is still found",
       %{pid_file: pid_file} = context do
    {out, 0} = System.cmd("sh", ["-c", "sleep 60 >/dev/null 2>&1 & echo $!"])
    unrelated = out |> String.trim() |> String.to_integer()
    on_exit(fn -> System.cmd("kill", ["-KILL", Integer.to_string(unrelated)]) end)

    assert {0, _peak, :ok} = run_leaver(context, "exec env -i sh -c 'exec sleep 60'")

    lane = pid_file |> File.read!() |> String.to_integer()
    refute running?(fn pid, _row -> pid == lane end)
    assert running?(fn pid, _row -> pid == unrelated end)
  end

  describe "the lane's report" do
    setup %{tmp_dir: tmp, script: script, pid_file: pid_file} do
      root = Gatehouse.Fixture.write!("lanes_project", "lanes")
      {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
      on_exit(fn -> File.rm_rf!(root) end)

      work = Path.join(tmp, "work-#{System.unique_integer([:positive])}")
      File.mkdir_p!(work)
      tag = "tick-#{System.unique_integer([:positive])}"
      loop = "while :; do echo #{tag}; sleep 0.2; done"

      File.write!(
        Path.join(root, "leak.sh"),
        ~S(#!/bin/sh
cd "$LEAK_WORK" && exec elixir "$LEAK_SCRIPT" "$LEAK_LOOP" 2500 "$LEAK_PID" $LEAK_END
)
      )

      File.chmod!(Path.join(root, "leak.sh"), 0o755)

      lane = fn finish ->
        env = [
          {"LEAK_WORK", work},
          {"LEAK_SCRIPT", script},
          {"LEAK_LOOP", loop},
          {"LEAK_PID", pid_file},
          {"LEAK_END", finish}
        ]

        [{"leak", "", {:script, "./leak.sh"}, env}]
      end

      %{root: root, work: work, tag: tag, lane: lane}
    end

    @tag scenario: "testing/FR-1523/S1"
    test "a green lane with a leftover fails by name", %{root: root, pid_file: pid_file} = c do
      error =
        assert_raise Mix.Error, fn ->
          Gatehouse.Tests.Lanes.run(c.lane.(""), nil, root: root, compile: false)
        end

      pid = pid_file |> File.read!() |> String.to_integer()
      work = Regex.escape(Path.basename(c.work))

      assert error.message =~
               ~r/leak: left pid #{pid} running: sh -c .*#{c.tag}.* \(in \S*#{work}\)/
    end

    @tag scenario: "testing/FR-1523/S2"
    test "a lane that ends what it started stays green", %{root: root} = c do
      assert :ok = Gatehouse.Tests.Lanes.run(c.lane.("end"), nil, root: root, compile: false)

      refute_received {:mix_shell, :error, [_]}
      refute running?(fn _pid, %{command: command} -> command =~ c.tag end)
    end
  end
end
