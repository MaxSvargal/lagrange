defmodule Gatehouse.GatesHeartbeatTest do
  @moduledoc "`testing/FR-1399`: a gate that prints nothing while it waits on running steps says what it waits on."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.{Gates, Step}

  defp pause(ms) do
    receive do
      :never -> :ok
    after
      ms -> :ok
    end
  end

  defp step(name, run), do: %Step{name: name, run: run, fix: {:edit, "x"}, after: []}

  defp quiet(name, ms), do: step(name, fn _argv -> pause(ms) end)

  defp chatty(name, ms) do
    step(name, fn _argv ->
      for _ <- 1..div(ms, 250) do
        IO.puts("tick")
        pause(250)
      end
    end)
  end

  defp beats(output), do: Regex.scan(~r/^gate: .*waiting on .*$/m, output) |> List.flatten()

  @tag scenario: "testing/FR-1399/S1"
  test "a long quiet step gets a heartbeat naming it" do
    output =
      capture_io(fn ->
        Gates.run([quiet("slow_a", 3_300), quiet("slow_b", 3_300)], heartbeat_ms: 1_000)
      end)

    named = Enum.filter(beats(output), &(&1 =~ "slow_a"))
    assert length(named) >= 2, output
    assert hd(named) =~ ~r/^gate: \d+s; waiting on .*slow_a \d+s/, output
  end

  @tag scenario: "testing/FR-1399/S1"
  test "a step that prints every quarter second gets none" do
    output =
      capture_io(fn ->
        Gates.run([chatty("busy_a", 2_500), chatty("busy_b", 2_500)], heartbeat_ms: 1_000)
      end)

    assert beats(output) == [], output
  end
end
