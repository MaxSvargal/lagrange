defmodule Lagrange.Loop.WeightsTableTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Config, Weights}
  alias Lagrange.Loop.Agent.Stream

  # coding-loop/FR-2184/S1
  @tag subject: "coding-loop/FR-2184/S1"
  test "default weights are the reference shares" do
    assert Weights.defaults() == [
             input: 1.0,
             cache_creation: 1.25,
             cache_creation_1h: 2.0,
             cache_read: 0.05,
             output: 5.0
           ]
  end

  # coding-loop/FR-2184/S2
  @tag subject: "coding-loop/FR-2184/S2"
  test "the walls fall at the same point for the recorded week" do
    read = 1_193_910_264
    write_1h = 42_481_938
    input = 33_566
    output = 9_400_553

    old = read * 0.1 + write_1h * 1.25 + input * 1 + output * 5

    new =
      Weights.weigh(%{
        input: input,
        cache_creation: write_1h,
        cache_write_1h: write_1h,
        cache_read: read,
        output: output
      })

    config = Config.validate([])
    old_multiple = old / 18
    new_multiple = new / config[:session_spend]

    assert abs(new_multiple / old_multiple - 1) <= 0.02
    assert abs(new / config[:change_spend] / (old / 72) - 1) <= 0.02
  end

  @tag subject:
         "Lagrange.Loop.Weights/writes-the-stream-does-not-split-by-ttl-weigh-as-five-minute-writes"
  test "writes the stream does not split by TTL weigh as five-minute writes" do
    assert Weights.weigh(%{cache_creation: 1000}) == 1250
    assert Weights.weigh(%{"cache_creation" => 1000, "cache_write_1h" => 400}) == 1550
  end

  @tag subject: "Lagrange.Loop.Weights/a-turn-s-one-hour-writes-are-weighed-at-the-one-hour-share"
  test "a turn's one-hour writes are weighed at the one-hour share" do
    usage = %{
      "input_tokens" => 0,
      "cache_creation_input_tokens" => 1000,
      "cache_read_input_tokens" => 0,
      "output_tokens" => 0,
      "cache_creation" => %{"ephemeral_1h_input_tokens" => 1000}
    }

    events = [%{"type" => "assistant", "message" => %{"id" => "m", "usage" => usage}}]

    assert Stream.figures(events).weighted == 2000
  end

  @tag subject: "Lagrange.Loop.Weights/a-four-class-weights-setting-stays-valid"
  test "a four-class weights setting stays valid" do
    weights = [input: 1, cache_creation: 1.25, cache_read: 0.1, output: 5]
    assert Weights.validate!(weights) == weights
    assert Weights.from(budget: [weights: weights])[:cache_creation_1h] == 2.0
  end
end
