defmodule LagrangeTestKit.LoadDefaultsTest do
  @moduledoc "`testing/FR-1486`: the kit's own default waits follow the run's factor."
  # protects: the kit's default waits (Within.until, the watchdog ceiling) stretched on a
  # loaded host, so a slow but live run is not called hung
  use ExUnit.Case, async: false

  alias LagrangeTestKit.{Load, Watchdog, Within}

  setup do
    previous = Load.keep(%{factor: 4.0, load: 64.0, cpus: 16})
    on_exit(fn -> Load.keep(previous) end)
  end

  defp fake_time do
    Process.put(:now, 0)

    [
      clock: fn -> Process.get(:now) end,
      pause: fn ms -> Process.put(:now, Process.get(:now) + ms) end
    ]
  end

  @tag scenario: "testing/FR-1486/S1"
  test "Within.until with no timeout waits 1 s times the factor; a given timeout is kept" do
    assert_raise ExUnit.AssertionError, fn -> Within.until(fn -> false end, fake_time()) end
    assert Process.get(:now) == 4_000

    assert_raise ExUnit.AssertionError, fn ->
      Within.until(fn -> false end, [timeout: 300] ++ fake_time())
    end

    assert Process.get(:now) == 300
  end

  @tag scenario: "testing/FR-1486/S2"
  test "the watchdog ceiling is scaled, so it stays above the scaled test timeout" do
    assert Watchdog.default_silence_ms() == 3_600_000
    assert Watchdog.default_silence_ms() > Load.exunit(timeout: 180_000)[:timeout]
  end
end
