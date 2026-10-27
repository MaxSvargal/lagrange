defmodule Lagrange.Test.EventuallyTest do
  use ExUnit.Case, async: true

  import Lagrange.Test, only: [eventually: 1, eventually: 2]

  @tag subject: "Lagrange.Test.eventually/2#value"
  test "answers the first truthy value" do
    counter = :counters.new(1, [])

    assert eventually(fn ->
             :counters.add(counter, 1, 1)
             :counters.get(counter, 1) >= 3 && :done
           end) == :done

    assert :counters.get(counter, 1) == 3
  end

  @tag subject: "Lagrange.Test.eventually/2#assertion"
  test "retries a failing assertion until it holds" do
    parent = self()
    spawn(fn -> send(parent, :ready) end)

    assert eventually(fn ->
             assert_received :ready
             :ok
           end) == :ok
  end

  @tag subject: "Lagrange.Test.eventually/2#budget"
  test "fails with the last value once its budget runs out" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        eventually(fn -> nil end, budget_ms: 40, step_ms: 10)
      end

    assert error.message =~ "still nil"
  end

  @tag subject: "Lagrange.Test.eventually/2#last_assertion"
  test "fails with the last assertion once its budget runs out" do
    assert_raise ExUnit.AssertionError, ~r/never/, fn ->
      eventually(fn -> flunk("never") end, budget_ms: 40, step_ms: 10)
    end
  end
end
