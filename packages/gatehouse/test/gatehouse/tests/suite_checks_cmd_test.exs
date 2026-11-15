defmodule Gatehouse.Tests.SuiteChecksCmdTest do
  # protects: a seeded `mix test` that exits before its port is inspected still returns its output (the seed-repeat crashed with a MatchError on a nil os_pid under a loaded host)
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a command whose port closed before it is inspected returns its queued output", %{
    tmp_dir: dir
  } do
    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["-c", "echo ran"],
        cd: dir
      ])

    closed!(port)

    assert SuiteChecks.await(port, 60_000) == {:ok, "ran\n"}
  end

  # Waits until the command has exited and its port closed, leaving its
  # output and exit status in the mailbox: the state a loaded host produces.
  defp closed!(port, tries \\ 500) do
    cond do
      Port.info(port) == nil -> :ok
      tries == 0 -> flunk("the port never closed")
      true -> Process.sleep(10) && closed!(port, tries - 1)
    end
  end

  test "commands that exit at once never crash the seeded run", %{tmp_dir: dir} do
    results = for _ <- 1..200, do: SuiteChecks.cmd("sh", ["-c", "echo ran"], dir, [], 60_000)

    assert Enum.all?(results, &(&1 == {:ok, "ran\n"}))
  end

  test "a command past its deadline is stopped with its output so far", %{tmp_dir: dir} do
    assert {:stopped, "started\n"} =
             SuiteChecks.cmd("sh", ["-c", "echo started; exec sleep 30"], dir, [], 300)
  end
end
