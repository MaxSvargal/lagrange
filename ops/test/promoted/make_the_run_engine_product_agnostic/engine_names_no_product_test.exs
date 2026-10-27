Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.MakeTheRunEngineProductAgnostic.EngineNamesNoProductTest do
  @moduledoc """
  `engine/FR-391/S1` -- the engine's source names no product.
  `engine/FR-391/S2` -- a product's source is measured, and it names the engine.
  `engine/FR-391/S3` -- the engine's source holds no atom naming a product's role, gate or
  precondition: the `engine_names_no_product_word` source rule.
  """
  use ExUnit.Case, async: true

  @products ~w(Build Design Studio)

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag subject: "engine/FR-391/no-module-under-axonn-engine-references"
  test "no module under Lagrange.Engine references a product" do
    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())

    edges =
      for product <- @products,
          count = Map.get(measured, {"Engine", product}, 0),
          count > 0,
          do: {product, count}

    assert edges == [], "Lagrange.Engine references products: #{inspect(edges)}"
  end

  @tag subject: "engine/FR-391/the-product-namespace-is-a-measured"
  test "the product namespace is a measured node that depends on the engine" do
    assert "Build" in Ops.DomainGraph.nodes()

    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())

    assert Map.get(measured, {"Build", "Engine"}, 0) > 0
    assert Map.get(measured, {"Design", "Engine"}, 0) > 0
  end
end
