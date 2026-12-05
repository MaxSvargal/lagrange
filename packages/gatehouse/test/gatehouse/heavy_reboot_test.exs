defmodule Gatehouse.HeavyRebootTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1241, the heavy-run queue outlives a reboot and a dead holder

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1241/S1" do
    @describetag scenario: "testing/FR-1241/S1"

    test "after a reboot the running run is lost and the queue runs in order", %{tmp_dir: dir} do
      context = queue(dir)
      a = enqueue(context, "A")
      assert_started("A")
      enqueue(context, "B")
      enqueue(context, "C")

      # The reboot: every runner and command dies at once, so no runner
      # left marks A lost before the boot pass does. A's command goes after
      # its runner, which so cannot record an exit.
      kill_runners(context)
      kill(command_pid(context, "A"))

      assert {_, 0} = heavy(context, ["boot"])
      assert ticket(context, a)["state"] == "lost"

      b = assert_started("B")
      release(b)
      c = assert_started("C")
      assert {_, 75} = heavy(context, ["wait", a])
      release(c)
    end
  end

  describe "testing/FR-1241/S2" do
    @describetag scenario: "testing/FR-1241/S2"

    test "a holder killed with SIGKILL frees its seat for the next run in five seconds",
         %{tmp_dir: dir} do
      context = queue(dir)
      a = enqueue(context, "A")
      assert_started("A")
      enqueue(context, "B")
      refute_started(1_500)

      kill(ticket(context, a)["pid"])
      assert_started("B", 5_000)
      assert lost_within(context, a, 5_000)
    end
  end

  defp lost_within(context, id, ms) do
    ticket(context, id)["state"] == "lost" or
      (ms > 0 and Process.sleep(100) == :ok and lost_within(context, id, ms - 100))
  end
end
