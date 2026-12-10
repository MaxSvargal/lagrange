defmodule Lagrange.Loop.PricesTest do
  # protects: coding-loop/FR-2166 each model call priced by its own model, the haiku
  # context step, the entry model for a call with no model, an unknown model counted
  # and not guessed; coding-loop/FR-2167 the 5% gap check against the CLI's cost.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Prices, Weights}
  alias Lagrange.Loop.Agent.Stream

  defp events(name) do
    Path.expand("../../fixtures/loop/streams/#{name}.jsonl", __DIR__)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
  end

  defp figures(events, prices \\ Prices.defaults()),
    do: Stream.figures(events, Weights.defaults(), prices)

  defp with_cli_cost(events, usd) do
    Enum.map(events, fn
      %{"type" => "result"} = r -> Map.put(r, "total_cost_usd", usd)
      e -> e
    end)
  end

  @tag scenario: "coding-loop/FR-2166/S1"
  test "one sonnet call: 0.016, and 0.032 on opus" do
    sonnet = events("price_sonnet_call")
    assert_in_delta figures(sonnet).cost, 0.016, 1.0e-9

    opus =
      Enum.map(sonnet, fn
        %{"message" => m} = e -> put_in(e, ["message"], Map.put(m, "model", "claude-opus-5-5"))
        e -> e
      end)

    assert_in_delta figures(opus).cost, 0.032, 1.0e-9
    assert figures(sonnet).cost_unpriced_tokens == 0
  end

  @tag scenario: "coding-loop/FR-2166/S2"
  test "the haiku context step prices every token of the call above 100000" do
    f = figures(events("price_haiku_step"))
    assert_in_delta f.cost, 0.0055 + 0.0575, 1.0e-9
  end

  @tag scenario: "coding-loop/FR-2166/S3"
  test "a scout call is priced as haiku, a call with no model as the entry model" do
    f = figures(events("price_scout_turn"))
    assert_in_delta f.cost, 0.016 + 0.00035 + 0.016, 1.0e-9
    assert f.cost_unpriced_tokens == 0
  end

  @tag scenario: "coding-loop/FR-2166/S4"
  test "an unknown model adds to the unpriced tokens, a synthetic call costs nothing" do
    f = figures(events("price_unknown_model"))
    assert_in_delta f.cost, 0.016, 1.0e-9
    assert f.cost_unpriced_tokens == 3000
  end

  test "writes with no TTL split are priced as one-hour writes" do
    event = %{
      "type" => "assistant",
      "message" => %{
        "id" => "m",
        "model" => "claude-sonnet-5-5",
        "content" => [],
        "usage" => %{"cache_creation_input_tokens" => 1_000_000}
      }
    }

    assert_in_delta figures([event]).cost, 4.0, 1.0e-9
  end

  test "the result's output beyond the calls' is priced at the entry model" do
    events = events("price_sonnet_call")

    events =
      Enum.map(events, fn
        %{"type" => "result"} = r -> put_in(r, ["usage", "output_tokens"], 1_000_500)
        e -> e
      end)

    assert_in_delta figures(events).cost, 0.016 + 10.0, 1.0e-6
  end

  test "a product key replaces a default and the longest key wins" do
    prices =
      Prices.from(
        budget: [
          prices: [
            sonnet: [input: 1, output: 1, cache_read: 1, cache_write_5m: 1, cache_write_1h: 1],
            "sonnet-5-5": [
              input: 0,
              output: 0,
              cache_read: 0,
              cache_write_5m: 0,
              cache_write_1h: 0
            ]
          ]
        ]
      )

    assert Prices.price(prices, "claude-sonnet-5-5", 10).input == 0
    assert Prices.price(prices, "claude-sonnet-5", 10).input == 1
    assert Prices.price(prices, "claude-opus-5-5", 10).input == 4
  end

  test "config refuses a negative, unknown, missing price or a bad above" do
    ok = [input: 1, output: 1, cache_read: 1, cache_write_5m: 1, cache_write_1h: 1]
    assert Prices.validate!(x: ok) == [x: ok]
    assert_raise ArgumentError, fn -> Prices.validate!(x: Keyword.put(ok, :input, -1)) end
    assert_raise ArgumentError, fn -> Prices.validate!(x: Keyword.put(ok, :bogus, 1)) end
    assert_raise ArgumentError, fn -> Prices.validate!(x: Keyword.delete(ok, :output)) end
    assert_raise ArgumentError, fn -> Prices.validate!(x: ok ++ [above: 0, beyond: ok]) end
    assert_raise ArgumentError, fn -> Prices.validate!(x: ok ++ [above: 5]) end
    assert Prices.validate!(x: ok ++ [above: 5, beyond: ok])
  end

  @tag scenario: "coding-loop/FR-2167/S1"
  test "a gap is recorded with both figures" do
    f = "price_sonnet_call" |> events() |> with_cli_cost(0.020) |> figures()
    assert %{"computed" => 0.016, "cli" => 0.020} = f.cost_gap
  end

  @tag scenario: "coding-loop/FR-2167/S2"
  test "rounding is not a gap" do
    f = "price_sonnet_call" |> events() |> with_cli_cost(0.0162) |> figures()
    assert f.cost_gap == nil
  end

  test "no gap check when a call is unpriced or the CLI reports no cost" do
    unknown = "price_unknown_model" |> events() |> with_cli_cost(5.0) |> figures()
    assert unknown.cost_gap == nil
    assert figures(events("price_haiku_step")).cost_gap == nil
  end

  test "a turn of several invocations compares the sum of their costs" do
    one = with_cli_cost(events("price_sonnet_call"), 0.008)
    f = figures(one ++ [%{"type" => "result", "total_cost_usd" => 0.008}])
    assert f.cost_gap == nil
  end
end
