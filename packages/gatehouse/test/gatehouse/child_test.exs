defmodule Gatehouse.ChildTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1397, a child's exit reaches its caller whatever a process it started still holds

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @guard Path.join(:code.priv_dir(:gatehouse), "heavy_guard.pl")

  defp run_guarded(dir, script) do
    port =
      Port.open({:spawn_executable, System.find_executable("perl")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: [@guard, Path.join(dir, "run.signal"), "/bin/sh", "-c", script]
      ])

    collect(port, "")
  end

  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} -> collect(port, acc <> data)
      {^port, {:exit_status, status}} -> {acc, status}
    after
      12_000 -> flunk("no exit status within 12 s, output so far: #{inspect(acc)}")
    end
  end

  defp alive?(pid) do
    case System.cmd("ps", ["-o", "stat=", "-p", pid], stderr_to_stdout: true) do
      {out, 0} -> not String.starts_with?(String.trim(out), "Z")
      _ -> false
    end
  end

  @tag scenario: "testing/FR-1397/S1"
  test "a grandchild holding the output does not delay the exit", %{tmp_dir: dir} do
    {out, status} = run_guarded(dir, "sleep 600 & echo started $!; exit 3")

    assert status == 3
    assert out =~ "started"
    [_, pid] = Regex.run(~r/started (\d+)/, out)
    refute alive?(pid)
  end

  defp timed(fun) do
    {micros, result} = :timer.tc(fun)
    {result, div(micros, 1000)}
  end

  @tag scenario: "testing/FR-1397/S1"
  test "Gatehouse.Child.cmd returns the status of a child whose grandchild holds the output" do
    {{out, status}, ms} =
      timed(fn -> Gatehouse.Child.cmd("sh", ["-c", "sleep 600 & echo started $!; exit 3"]) end)

    assert status == 3
    assert out =~ "started"
    assert ms < 12_000
    [_, pid] = Regex.run(~r/started (\d+)/, out)
    refute alive?(pid)
  end

  @tag scenario: "testing/FR-1397/S2"
  test "a quiet child is ended with the hung line" do
    script = "sleep 600 & echo first $!; wait"

    {{out, status}, ms} =
      timed(fn -> Gatehouse.Child.cmd("sh", ["-c", script], hang_ms: 1_500) end)

    assert status == 124
    assert out =~ "first"
    assert out =~ ~r/hung: printed nothing and used no CPU for [\d.]+ minutes: sh -c .* in /
    assert out =~ File.cwd!()
    assert ms < 12_000
    [_, pid] = Regex.run(~r/first (\d+)/, out)
    refute alive?(pid)
  end

  @tag scenario: "testing/FR-1397/S3"
  test "a busy child that prints nothing is not hung" do
    script = "end=$((SECONDS+4)); while [ $SECONDS -lt $end ]; do :; done"

    assert {"", 0} = Gatehouse.Child.cmd("bash", ["-c", script], hang_ms: 1_500)
  end

  test "a nil env value unsets the variable, as System.cmd/3 does" do
    assert {"[]\n", 0} =
             Gatehouse.Child.cmd("sh", ["-c", "echo \"[$HOME]\""],
               env: [{"HOME", nil}],
               hang_ms: 0
             )
  end

  @tag scenario: "testing/FR-1397/S4"
  test "a child past its deadline is ended with the timed-out line" do
    script = "while true; do echo tick; sleep 0.1; done"

    {{out, status}, ms} =
      timed(fn -> Gatehouse.Child.cmd("sh", ["-c", script], deadline_ms: 2_000, hang_ms: 0) end)

    assert status == 124
    assert out =~ "tick"
    assert out =~ ~r/timed out after [\d.]+ minutes: sh -c .* in /
    assert ms < 13_000
  end
end
