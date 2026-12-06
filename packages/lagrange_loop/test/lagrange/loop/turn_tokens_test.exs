defmodule Lagrange.Loop.TurnTokensTest do
  # protects: coding-loop/FR-2106 a turn's figures carry its distinct model
  # calls, the cache writes split by TTL, the first call's cache read and write
  # and each rate_limit_event as a reading, from a recorded stream.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Agent.Stream

  @stream Path.expand("../../fixtures/loop/streams/channel_additional_context.jsonl", __DIR__)

  defp events do
    @stream
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
  end

  @reading %{
    "type" => "rate_limit_event",
    "rate_limit_info" => %{
      "status" => "allowed_warning",
      "rateLimitType" => "seven_day",
      "utilization" => 0.42,
      "resetsAt" => 1_796_000_000
    }
  }

  @tag scenario: "coding-loop/FR-2106/S1"
  test "a recorded stream's calls, TTL writes, first call and readings" do
    figures = Stream.figures(events() ++ [@reading])

    assert figures.calls == 2
    assert figures.cache_creation == 4806 + 146
    assert figures.cache_write_1h == figures.cache_creation
    assert figures.cache_write_5m == 0
    assert {figures.first_read, figures.first_write} == {22_856, 4806}

    assert figures.readings == [
             %{
               "window" => "seven_day",
               "status" => "allowed_warning",
               "utilization" => 0.42,
               "resets_at" => 1_796_000_000
             }
           ]
  end

  @tag scenario: "coding-loop/FR-2106/S1"
  test "a usage with no TTL map writes neither TTL" do
    call = %{
      "type" => "assistant",
      "message" => %{
        "id" => "m1",
        "usage" => %{"input_tokens" => 3, "cache_creation_input_tokens" => 50}
      }
    }

    figures = Stream.figures([call])

    assert {figures.cache_write_5m, figures.cache_write_1h} == {0, 0}
    assert {figures.first_read, figures.first_write, figures.readings} == {0, 50, []}
  end
end
