defmodule Gatehouse.Tests.WatchLeftoverTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Watch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # A VM that opens a port on `sh -c COMMAND` in a session of its own, writes
  # the port's pid, lasts past one sample of Watch and exits without closing it.
  @leaver ~S"""
  [command, ms, pid_file] = System.argv()

  port =
    Port.open({:spawn_executable, System.find_executable("perl")},
      args: ["-MPOSIX", "-e", "POSIX::setsid(); exec @ARGV", "sh", "-c", command]
    )

  {:os_pid, pid} = Port.info(port, :os_pid)
  File.write!(pid_file, Integer.to_string(pid))
  Process.sleep(String.to_integer(ms))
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
    term = Path.join(tmp, "term")

    loop =
      "trap 'echo term > #{term}; exit 0' TERM; while :; do echo #{tag}; sleep 0.2; done"

    assert {0, _peak, :ok} = run_leaver(context, loop)

    refute running?(fn _pid, %{command: command} -> command =~ tag end)
    assert File.read!(term) == "term\n"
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
end
