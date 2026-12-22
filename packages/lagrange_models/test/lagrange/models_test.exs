defmodule Lagrange.ModelsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Models

  @classes [:input, :output, :cache_read, :cache_write_5m, :cache_write_1h]

  # model-access/FR-082/S1
  @tag subject: "model-access/FR-082/S1"
  test "an alias and a full id find the same row" do
    row = Models.row("claude-opus-5-6")

    assert Models.row("opus") == row
    assert row.family == "opus"
    assert Models.family("opus") == "opus"
    assert Enum.all?(@classes, &is_number(row.prices[&1]))
  end

  @tag subject: "Lagrange.Models/a-provider-id-finds-the-row-of-its-model"
  test "a provider id finds the row of its model" do
    assert Models.row("anthropic.claude-opus-5-5-v1:0") == Models.row("claude-opus-5-5")
    assert Models.row("global.anthropic.claude-opus-5-6") == Models.row("claude-opus-5-6")

    assert Models.row("claude-haiku-4-5@20251001") ==
             Models.row("claude-haiku-4-5-20251001")
  end

  # model-access/FR-082/S2
  @tag subject: "model-access/FR-082/S2"
  test "the context step applies above its bound" do
    row = %{
      prices: %{input: 0.10, output: 0.50},
      above: {100_000, %{input: 0.50, output: 2.50}}
    }

    assert Models.prices(row, 150_000).input == 0.50
    assert Models.prices(row, 50_000).input == 0.10
    assert Models.prices(row, 100_000).input == 0.10
  end

  # model-access/FR-082/S3
  @tag subject: "model-access/FR-082/S3"
  test "an unknown model is unknown, not an error" do
    assert Models.row("claude-opus-9") == :unknown
    assert Models.family("claude-opus-9") == :unknown
    assert Models.limit_family("seven_day_mythic") == :unknown
    assert Models.limit_family("seven_day") == :unknown
    assert Models.limit_family("seven_day_sonnet") == "sonnet"
  end

  # model-access/FR-082/S4
  @tag subject: "model-access/FR-082/S4"
  test "one alias, one row" do
    aliases = Models.rows() |> Map.values() |> Enum.flat_map(& &1.aliases)

    assert aliases == Enum.uniq(aliases)
    assert "haiku" in aliases
  end

  @tag subject:
         "Lagrange.Models/the-shares-are-the-reference-family-s-prices-over-its-input-price"
  test "the shares are the reference family's prices over its input price" do
    assert Models.shares() == %{
             input: 1.0,
             output: 5.0,
             cache_read: 0.05,
             cache_write_5m: 1.25,
             cache_write_1h: 2.0
           }
  end
end
