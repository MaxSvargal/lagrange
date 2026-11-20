defmodule LagrangeTestKit.WithinTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Within

  defp fake_time do
    Process.put(:now, 0)
    Process.put(:pauses, [])

    [
      clock: fn -> Process.get(:now) end,
      pause: fn ms ->
        Process.put(:now, Process.get(:now) + ms)
        Process.put(:pauses, Process.get(:pauses) ++ [ms])
      end
    ]
  end

  defp answers(values) do
    Process.put(:answers, values)

    fn ->
      Process.put(:calls, Process.get(:calls, 0) + 1)

      case Process.get(:answers) do
        [last] -> last
        [value | rest] -> Process.put(:answers, rest) && value
      end
    end
  end

  @tag scenario: "testing/FR-1099/S1"
  test "a state that is already true returns after one call and no pause" do
    assert Within.until(answers([true]), [timeout: 2_000] ++ fake_time()) == true
    assert Process.get(:calls) == 1
    assert Process.get(:pauses) == []
  end

  @tag scenario: "testing/FR-1099/S2"
  test "a state that becomes true returns after three calls and growing pauses" do
    assert Within.until(answers([false, nil, :ready]), [timeout: 2_000] ++ fake_time()) ==
             :ready

    assert Process.get(:calls) == 3
    assert [first, second] = Process.get(:pauses)
    assert second > first
    assert first + second < 2_000
  end

  @tag scenario: "testing/FR-1099/S3"
  test "a state that never comes fails at the deadline, naming the label and the last value" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        Within.until(
          answers([{:waiting, 3}]),
          [timeout: 100, label: "ready queue"] ++ fake_time()
        )
      end

    assert error.message =~ "ready queue"
    assert error.message =~ "{:waiting, 3}"
    assert Enum.sum(Process.get(:pauses)) == 100
    assert Process.get(:now) == 100
  end
end
