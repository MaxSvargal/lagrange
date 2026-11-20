defmodule Gatehouse.CappedHeapsLateTest do
  @moduledoc "A step keeps its result when the heap figure is late (`verification/FR-905`)."
  use ExUnit.Case, async: false

  alias Gatehouse.Capped

  @tag scenario: "verification/FR-905/S4"
  test "a run whose heap monitor does not answer keeps its value and reports the floor" do
    assert Capped.measure() == :heap
    heaps = Process.whereis(Capped.Heaps)
    :sys.suspend(heaps)

    try do
      assert {:ok, :done, peak} =
               Capped.run(fn -> :done end, Capped.cap(:step), sample: true, heaps_timeout: 50)

      assert peak == Capped.Heaps.floor_bytes()
    after
      :sys.resume(heaps)
    end
  end
end
