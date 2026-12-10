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

  # scout_call.jsonl: one real coder turn (CLI 2.1.340, sonnet coder, haiku
  # scout), recorded by hand once. Its `result.usage` holds the coder's tokens
  # alone (input 4 = the coder's two calls), so the coder's figures are the
  # main chain as reported.
  defp scout_events do
    Path.expand("../../fixtures/loop/streams/scout_call.jsonl", __DIR__)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
  end

  @tag scenario: "coding-loop/FR-2161/S1"
  test "three scout calls are counted apart and the coder's figures hold none of them" do
    f = Stream.figures(scout_events())

    assert f.scout_calls == 3
    assert f.scout_input == 6
    assert f.scout_cache_creation == 4358 + 1301 + 1006
    assert f.scout_cache_read == 4358 + 5659
    assert f.scout_output == 17 + 8 + 3
    assert f.scout_over_100k == 0
    assert f.scout_weighted > 0

    assert f.calls == 2
    assert f.input == 4
    assert f.cache_creation == 12_737 + 851
    assert f.cache_read == 12_737
    assert f.peak == 12_737 + 851 + 2
  end

  test "the scout's calls are priced by their own model in the turn's cost" do
    f = Stream.figures(scout_events())
    assert f.cost_unpriced_tokens == 0
    assert f.cost > 0
  end

  # `result.modelUsage` bills the scout 1506 output tokens against 28 streamed;
  # the shortfall is priced at the scout's own model, so the computed cost
  # lands within 5% of the CLI's total_cost_usd (0.0606) and no gap is recorded.
  test "the scout's output shortfall from modelUsage closes the cost gap" do
    events = scout_events()
    f = Stream.figures(events)
    cli = for %{"type" => "result", "total_cost_usd" => n} <- events, do: n

    assert f.cost_gap == nil
    assert_in_delta f.cost, Enum.sum(cli), 0.05 * Enum.sum(cli)
  end
end
