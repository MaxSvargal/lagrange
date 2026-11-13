defmodule Gatehouse.HeavyQueueTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1239, heavy runs queue first come, first served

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

      enqueue(context, "R", [], ["--after", p])
      enqueue(context, "S")
      assert_started("S")
      refute_started()

      release(predecessor)
      assert_started("R")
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
