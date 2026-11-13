defmodule Gatehouse.Graph.IncubatingTest do
  # protects: platform/FR-255 - an incubating package is its product's tier and names no product module
  use ExUnit.Case, async: true

  alias Gatehouse.Graph.Layers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @incubating %{"packages/shop_docs" => :shop, "packages/shop_regs" => :shop}
  @layers [product: %{shop: ["lib/shop/", "packages/shop_docs/", "packages/shop_regs/"]}]

  @tag scenario: "platform/FR-255/S1"
  test "an incubating file naming a product module is one :incubating violation" do
    docs = "packages/shop_docs/lib/a.ex"

    assert Layers.incubating_kind(docs, "lib/shop/orders.ex", true, @incubating) == :incubating
    assert Layers.incubating_kind(docs, "packages/shop_regs/lib/r.ex", true, @incubating) == nil
    assert Layers.incubating_kind(docs, "packages/shop_docs/lib/b.ex", false, @incubating) == nil
    assert Layers.owner(docs, @layers) == {:product, :shop}
  end

  @tag scenario: "platform/FR-255/S2"
  test "a product file naming the package passes unless the module is internal" do
    shop = "lib/shop/orders.ex"

    assert Layers.incubating_kind(shop, "packages/shop_docs/lib/a.ex", true, @incubating) == nil

    assert Layers.incubating_kind(shop, "packages/shop_docs/lib/a.ex", false, @incubating) ==
             :private

    assert Layers.incubating_kind(shop, "lib/shop/other.ex", false, @incubating) == nil
  end

  @tag scenario: "platform/FR-255/S3"
  test "a directory that is not a tested Mix project is named", %{tmp_dir: dir} do
    for {rel, body} <- %{
          "packages/shop_docs/mix.exs" => "",
          "packages/shop_docs/test/.keep" => "",
          "packages/shop_regs/mix.exs" => "",
          "packages/shop_none/test/.keep" => ""
        } do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    incubating = Map.put(@incubating, "packages/shop_none", :shop)

    assert Layers.incubating_problems(dir, incubating, @layers) == [
             {"packages/shop_none", "not covered by product shop"},
             {"packages/shop_none", "no mix.exs"},
             {"packages/shop_regs", "no test directory"}
           ]
  end

  @tag scenario: "platform/FR-255/S4"
  test "moving a row to a capability leaves every reference kind as it was" do
    moved = [capability: ["packages/shop_docs/"], product: %{shop: ["lib/shop/"]}]
    rules = [upward: [capability: [:product]]]
    docs = "packages/shop_docs/lib/a.ex"

    assert Layers.kind(
             Layers.owner("lib/shop/o.ex", moved),
             Layers.owner(docs, moved),
             true,
             rules
           ) ==
             nil

    assert Layers.kind(
             Layers.owner(docs, moved),
             Layers.owner("lib/shop/o.ex", moved),
             true,
             rules
           ) ==
             :upward

    assert Layers.incubating_kind(docs, "lib/shop/o.ex", true, @incubating) == :incubating
  end
end
