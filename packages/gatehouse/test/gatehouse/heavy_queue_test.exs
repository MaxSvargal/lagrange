defmodule Gatehouse.HeavyQueueTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1239, heavy runs queue first come, first served
  # guards: a queued run waiting forever on host seats its enqueuer unset: a user unit
  # starts in the user manager's environment, where a host's environment.d sets
  # GATEHOUSE_HOST_HEAVY_RUNS, so FR-1239/S2 hung at its second start in a host prepush

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1239/S1" do
    @describetag scenario: "testing/FR-1239/S1"

    test "runs queued behind a held seat start in the order they were enqueued", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")

      for name <- ["A", "B", "C"], do: enqueue(context, name)
      refute_started()

      Enum.reduce(["A", "B", "C"], holder, fn name, previous ->
        release(previous)
        assert_started(name)
      end)
      |> release()
    end
  end

  describe "testing/FR-1239/S2" do
    @describetag scenario: "testing/FR-1239/S2"

    test "a run after another waits for it while a later run takes the free seat",
         %{tmp_dir: dir} do
      context = queue(dir, 2)
      p = enqueue(context, "P")
      predecessor = assert_started("P")

      r = enqueue(context, "R", [], ["--after", p])
      enqueue(context, "S")
      assert_started("S")

      # The admitter passes over the queue in order, so with S started it has
      # already passed R over: R waits on P, and no start of R is in the mailbox.
      assert %{"state" => "queued", "after" => ^p} = ticket(context, r)
      refute_received {:tcp, _, _}

      release(predecessor)
      assert_started("R")
    end

    test "a runner its user manager starts drops a host bound its enqueuer unset",
         %{tmp_dir: dir} do
      # The one host seat the manager's bound would name is held for good.
      {:ok, held} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false)
      {:ok, host_seat} = :inet.port(held)

      context =
        dir
        |> queue()
        |> Map.update!(:env, &[{"GATEHOUSE_HOST_HEAVY_PORT", Integer.to_string(host_seat)} | &1])
        |> user_manager([{"GATEHOUSE_HOST_HEAVY_RUNS", "1"}])

      enqueue(context, "A")
      "A" |> assert_started() |> release()
    end
  end

  describe "testing/FR-1239/S3" do
    @describetag scenario: "testing/FR-1239/S3"

    test "an unknown predecessor is refused and nothing is queued", %{tmp_dir: dir} do
      context = queue(dir)

      {output, status} = heavy(context, ["enqueue", "--after", "zz", "--", "mix", "prepush"])

      assert status != 0
      assert output =~ "zz"
      assert Path.wildcard(Path.join(context.queue, "*.json")) == []
    end
  end
end
