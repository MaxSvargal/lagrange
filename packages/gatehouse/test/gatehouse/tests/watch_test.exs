defmodule Gatehouse.Tests.WatchTest do
  # protects: a lane command that exits before its port is inspected still reports its exit status (a fast lane on a fast host crashed the runner with a MatchError on a nil os_pid)
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Watch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a closed port's queued exit status is the result", %{tmp_dir: dir} do
    port = make_ref()
    send(self(), {port, {:data, "output"}})
    send(self(), {port, {:exit_status, 3}})

    assert Watch.exited(port) == {3, 0, :ok}
    assert Watch.cmd(["sh", "-c", "exit 4"], cd: dir) == {4, 0, :ok}
  end

  test "commands that exit at once never crash the watcher", %{tmp_dir: dir} do
    results = for _ <- 1..200, do: Watch.cmd(["true"], cd: dir)

    assert Enum.all?(results, &match?({0, _peak, :ok}, &1))
  end
end
