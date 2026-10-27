defmodule Lagrange.Engine.ClockTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Clock
  alias Lagrange.Test.Clock, as: TestClock

  @tag subject: "Lagrange.Engine.Clock.now/0#frozen"
  test "a frozen clock stands still until it is advanced" do
    :ok = TestClock.freeze(~U[2026-01-01 00:00:00.000000Z])

    assert Clock.now() == ~U[2026-01-01 00:00:00.000000Z]
    assert TestClock.advance(1_500) == ~U[2026-01-01 00:00:01.500000Z]
    assert Clock.now() == ~U[2026-01-01 00:00:01.500000Z]
    assert Clock.in_ms(500) == ~U[2026-01-01 00:00:02.000000Z]
  end

  @tag subject: "Lagrange.Engine.Clock.monotonic_time/1#frozen"
  test "a frozen clock's monotonic time moves only with advance" do
    :ok = TestClock.freeze()
    before = Clock.monotonic_time(:millisecond)

    assert Clock.monotonic_time(:millisecond) == before
    TestClock.advance(250)
    assert Clock.monotonic_time(:millisecond) == before + 250
    micros = Clock.monotonic_time(:microsecond)
    TestClock.advance(1)
    assert Clock.monotonic_time(:microsecond) == micros + 1_000
  end

  @tag subject: "Lagrange.Engine.Clock.now/0#callers"
  test "a process the test starts reads the test's clock" do
    :ok = TestClock.freeze(~U[2026-01-01 00:00:00Z])
    TestClock.advance(60_000)

    assert Task.async(&Clock.now/0) |> Task.await() |> DateTime.compare(~U[2026-01-01 00:01:00Z]) ==
             :eq

    assert Task.async(&Clock.bound?/0) |> Task.await()
  end

  @tag subject: "Lagrange.Engine.Clock.now/0#unbound"
  test "with no clock bound the system's is read" do
    refute Clock.bound?()
    before = DateTime.utc_now()
    now = Clock.now()
    assert DateTime.compare(now, before) != :lt
    assert_in_delta Clock.monotonic_time(:second), System.monotonic_time(:second), 1
  end
end
