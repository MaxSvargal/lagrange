Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.MoveImagePlacementIntoDesign.FrameworkNamesNoProductTest do
  @moduledoc """
  `model-access/FR-042/S1` -- no framework node references a product node.

  Promoted out of the archived change move-image-placement-into-design.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag subject: "model-access/FR-042/no-l2-node-references-l3"
  test "no L2 node references an L3 node" do
    layers =
      Map.new(Ops.TestSupport.MeasuredTree.contexts(repo_root()), fn {name, entry} ->
        {name, entry[:layer]}
      end)

    edges =
      for {{from, to}, count} <- Ops.TestSupport.MeasuredTree.domain_graph(repo_root()),
          layers[from] == :l2,
          layers[to] == :l3,
          do: {from, to, count}

    assert layers["ModelAccess"] == :l2
    assert edges == [], "framework nodes reference products: #{inspect(edges)}"
  end
end
