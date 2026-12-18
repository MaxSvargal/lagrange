defmodule Mix.Tasks.LaneNewRoomTest do
  use ExUnit.Case, async: true

  # guards: testing/FR-9332, lane.new waits in the host's room before it creates the worktree

  @source Path.expand("../../../lib/mix/tasks/gatehouse.lane.new.ex", __DIR__)

  describe "testing/FR-9332/S1" do
    @describetag scenario: "testing/FR-9332/S1"

    test "the room wait comes before the worktree is created" do
      text = File.read!(@source)
      {wait, _} = :binary.match(text, ~s|Gatehouse.HeavyRun.Room.wait("lane"|)
      {create, _} = :binary.match(text, "LaneNew.create(")
      assert wait < create
    end
  end
end
