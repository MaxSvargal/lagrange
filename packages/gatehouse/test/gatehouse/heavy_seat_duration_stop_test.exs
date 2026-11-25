defmodule Gatehouse.HeavySeatDurationStopTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1515, a run stopped at its wall time is a sample of its seat's duration

  alias Gatehouse.HeavyRun.Seat

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp row(seconds, exit, extra \\ %{}),
    do: Map.merge(%{"kind" => "precommit", "seconds" => seconds, "exit" => exit}, extra)

  defp green(n), do: List.duplicate(row(219, 0), n)

  describe "testing/FR-1515/S1" do
    @describetag scenario: "testing/FR-1515/S1"

    test "the last five samples hold both stops", %{tmp_dir: dir} do
      rows = green(5) ++ [row(3600, 124), row(3600, 124)]

      assert Seat.duration("precommit", dir, rows) ==
               %{
                 "seconds" => Seat.median([219, 219, 219, 3600, 3600]),
                 "samples" => 5,
                 "source" => "history"
               }

      # The two stops are in the window: one more raises the prediction.
      assert %{"seconds" => 3600, "samples" => 5} =
               Seat.duration("precommit", dir, rows ++ [row(3600, 124)])
    end

    test "a stop counts at the larger of its seconds and its wall", %{tmp_dir: dir} do
      stops = List.duplicate(row(3590, 124, %{"wall" => 3600}), 3)
      assert %{"seconds" => 3600} = Seat.duration("precommit", dir, green(2) ++ stops)
      over = List.duplicate(row(3612, 124, %{"wall" => 3600}), 3)
      assert %{"seconds" => 3612} = Seat.duration("precommit", dir, green(2) ++ over)
    end
  end

  describe "testing/FR-1515/S2" do
    @describetag scenario: "testing/FR-1515/S2"

    test "a red row stays out", %{tmp_dir: dir} do
      rows = green(5) ++ [row(3000, 1)]

      assert Seat.duration("precommit", dir, rows) ==
               %{"seconds" => 219, "samples" => 5, "source" => "history"}

      assert %{"seconds" => 219, "samples" => 5} =
               Seat.duration("precommit", dir, green(5) ++ List.duplicate(row(3000, 1), 3))
    end
  end
end
