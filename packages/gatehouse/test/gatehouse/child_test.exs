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
end
