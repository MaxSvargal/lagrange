defmodule Lagrange.ModelAccess.CatalogTableTest do
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Catalog

  @plain %{input_tokens: 1000, output_tokens: 500}
  @cached Map.merge(@plain, %{cache_read_input_tokens: 2000, cache_creation_input_tokens: 400})

  @recorded [
    {"claude-haiku-4-5-20251001", @plain, false, :ok, "0.0035"},
    {"claude-haiku-4-5-20251001", @plain, true, :ok, "0.0035"},
    {"claude-opus-5-6", @plain, false, :ok, "0.014"},
    {"claude-opus-5-6", @plain, true, :ok, "0.014"},
    {"claude-sonnet-5-6", @plain, false, :ok, "0.007"},
    {"global.anthropic.claude-opus-5-6", @cached, false, :ok, "0.0168"},
    {"claude-opus-5-5", @plain, false, :ok, "0.014"},
    {"claude-opus-5-5", @plain, true, :ok, "0.028"},
    {"claude-sonnet-5", @plain, false, :ok, "0.007"},
    {"claude-sonnet-5", @plain, true, :ok, "0.007"},
    {"claude-sonnet-5-5", @plain, false, :ok, "0.007"},
    {"claude-sonnet-5-5", @plain, true, :ok, "0.007"},
    {"gpt-5.2-codex", @plain, false, :estimated, "0.014"},
    {"gpt-5.2-codex", @plain, true, :estimated, "0.014"},
    {"gpt-5.5", @plain, false, :estimated, "0.014"},
    {"gpt-5.5", @plain, true, :estimated, "0.014"},
    {"gpt-6-luna", @plain, false, :estimated, "0.014"},
    {"gpt-6-luna", @plain, true, :estimated, "0.014"},
    {"gpt-6-sol", @plain, false, :estimated, "0.014"},
    {"gpt-6-sol", @plain, true, :estimated, "0.014"},
    {"anthropic.claude-haiku-4-5-20251001-v1:0", @cached, false, :ok, "0.0042"},
    {"anthropic.claude-opus-5-5-v1:0", @cached, false, :ok, "0.0168"},
    {"anthropic.claude-opus-5-5-v1:0", @cached, true, :ok, "0.0336"},
    {"anthropic.claude-sonnet-5-5-v1:0", @cached, false, :ok, "0.0084"},
    {"anthropic.claude-sonnet-5-v1:0", @cached, true, :ok, "0.0084"},
    {"claude-haiku-4-5@20251001", @cached, false, :ok, "0.0042"},
    {"claude-opus-5-5", @cached, true, :ok, "0.0336"},
    {"claude-sonnet-5-5", @cached, false, :ok, "0.0084"},
    {"gpt-6-sol", @cached, false, :estimated, "0.0168"}
  ]

  # model-access/FR-083/S1
  @tag subject: "model-access/FR-083/S1"
  test "catalog prices are unchanged" do
    priced =
      for {model, usage, fast, _tag, _price} <- @recorded do
        {tag, price} = Catalog.price(model, usage, fast: fast)
        {model, usage, fast, tag, Decimal.to_string(price)}
      end

    assert priced == @recorded
  end

  # model-access/FR-083/S2
  @tag subject: "model-access/FR-083/S2"
  test "a repriced row reaches the catalog" do
    table = put_in(Lagrange.Models.rows(), ["claude-sonnet-5-5", :prices, :input], 3)

    assert {:ok, price} =
             Catalog.price("claude-sonnet-5-5", %{input_tokens: 1_000_000}, table: table)

    assert Decimal.equal?(price, 3)
  end

  @tag subject: "Lagrange.ModelAccess.Catalog/the-catalog-s-efforts-and-rates-are-the-table-s"
  test "the catalog's efforts and rates are the table's" do
    for {id, entry} <- Catalog.models(), row = Lagrange.Models.row(id), row != :unknown do
      assert entry.efforts == row.efforts
      assert entry.usd_per_mtok == Map.take(row.prices, [:input, :output])
      assert entry[:fast_usd_per_mtok] == row[:fast]
    end
  end
end
