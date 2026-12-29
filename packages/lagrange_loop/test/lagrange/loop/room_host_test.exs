defmodule Lagrange.Loop.RoomHostTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-9333, a turn asks the host's one admission decision beside the swap check

  alias Lagrange.Loop.Room

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @quiet %{
    cpu_some: 2.0,
    io_full: 0.5,
    idle: 0.6,
    avail_mb: 40_000,
    swap_mb: 100,
    mem_some: 0.57
  }

  defp calm_swap, do: [load_reader: fn -> %{swapped: 0} end]

  setup %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:room, dir)
    :ok
  end

  describe "coding-loop/FR-9333/S1" do
    @describetag scenario: "coding-loop/FR-9333/S1"

    test "a host without an idle core holds a turn the swap lets in, CPU pressure alone does not" do
      # An idle share of 0 is under one core on any host the test runs on.
      assert {:wait, "waiting: 0.0 idle cores of " <> _} =
               Room.check(calm_swap() ++ [reading: %{@quiet | idle: 0.0}])

      assert :ok = Room.check(calm_swap() ++ [reading: @quiet])
      assert :ok = Room.check(calm_swap() ++ [reading: %{@quiet | cpu_some: 32.45}])
    end

    test "a turn waits behind a better-ranked lane", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "1-000000-1-#{System.pid()}"), "lane")

      assert {:wait, "waiting: behind 1-000000-" <> _} =
               Room.check(calm_swap() ++ [reading: @quiet])
    end
  end

  describe "SCR-001 of admit-every-start-through-one-measured-room" do
    test "IO pressure over the gate bound lets an agent turn in" do
      assert :ok = Room.check(calm_swap() ++ [reading: %{@quiet | io_full: 40.46}])
      assert Gatehouse.HeavyRun.Room.held("gate", %{@quiet | io_full: 40.46}, 64) =~ "40.46"
    end
  end
end
