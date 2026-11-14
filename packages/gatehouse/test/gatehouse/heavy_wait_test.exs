defmodule Gatehouse.HeavyWaitTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1240, a caller waits on a heavy run by id and reads the queue

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1240/S1" do
    @describetag scenario: "testing/FR-1240/S1"

    test "wait started before the run returns its exit code and log tail", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")
      a = enqueue(context, "A", exit: 3, hold: false)

      waiter = Task.async(fn -> heavy(context, ["wait", a]) end)
      refute_started(1_500)

      release(holder)
      {output, status} = Task.await(waiter, 60_000)

      assert status == 3
      assert output =~ "A-out"
    end

    test "wait on an unknown id says so", %{tmp_dir: dir} do
      context = queue(dir)
      {output, status} = heavy(context, ["wait", "zz"])
      assert status != 0
      assert output =~ "no run with id zz"
    end

    test "wait at its deadline exits 124 and leaves the run queued", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")
      a = enqueue(context, "A", hold: false)

      assert {_, 124} = heavy(context, ["wait", a, "--deadline", "0.03"])
      assert ticket(context, a)["state"] == "queued"
      release(holder)
      assert {_, 0} = heavy(context, ["wait", a])
    end
  end

  describe "testing/FR-1240/S2" do
    @describetag scenario: "testing/FR-1240/S2"

    # Minutes scaled to seconds: a 3 s timeout, 5 s in the queue, 2 s of run.
    test "the timeout counts from admission, not from enqueue", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")
      b = enqueue(context, "B", [sleep: 2], ["--timeout", "0.05"])

      refute_started(5_000)
      release(holder)

      assert {_, 0} = heavy(context, ["wait", b])
      refute ticket(context, b)["timed_out"]
    end

    test "a run longer than its timeout is stopped and exits 124", %{tmp_dir: dir} do
      context = queue(dir)
      c = enqueue(context, "C", [sleep: 30], ["--timeout", "0.02"])

      assert {output, 124} = heavy(context, ["wait", c])
      assert output =~ "timed out"
      assert ticket(context, c)["timed_out"]
    end
  end

  describe "testing/FR-1240/S3" do
    @describetag scenario: "testing/FR-1240/S3"

    test "status lists the holder, then the queue in order with its after id", %{tmp_dir: dir} do
      context = queue(dir)
      h = enqueue(context, "H")
      assert_started("H")
      q1 = enqueue(context, "Q1")
      q2 = enqueue(context, "Q2", [], ["--after", q1])

      {output, 0} = heavy(context, ["status"])
      lines = String.split(output, "\n", trim: true)

      holder = Enum.find_index(lines, &(&1 =~ h))
      first = Enum.find_index(lines, &(&1 =~ q1 and not (&1 =~ q2)))
      second = Enum.find_index(lines, &(&1 =~ q2))

      assert Enum.at(lines, holder) =~ ~r/running \d+m \d\ds/
      assert holder < first and first < second
      assert Enum.at(lines, first) =~ ~r/1\. #{q1}  waiting \d+m \d\ds/
      assert Enum.at(lines, second) =~ ~r/2\. #{q2}  waiting \d+m \d\ds  after #{q1}/
    end
  end
end
