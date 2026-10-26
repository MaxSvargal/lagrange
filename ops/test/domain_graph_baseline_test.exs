defmodule Axonn.DomainGraphBaselineTest do
  @moduledoc """
  The layer rules over the domain reference graph, on fixture graphs, and a
  baseline that names only known nodes. The measured tree is the
  `domain_graph` precommit step's (`verification/FR-043`).
  """
  use ExUnit.Case, async: true

  @baseline_path "ops/baselines/domain_graph.tsv"

  defp repo_root, do: Path.expand("../..", __DIR__)

  @layers %{"Accounts" => :l1, "Routing" => :l1, "Engine" => :l2, "Build" => :l3}
  @ranks %{"Accounts" => 1, "Routing" => 2}

  defp forbidden(counts), do: Ops.DomainGraph.forbidden(counts, @layers, @ranks)

  @tag subject: "Ops.DomainGraph/forbidden-names-each-rule"
  test "each rule names its edge whatever the baseline admits" do
    for {edge, named} <- [
          {{"Accounts", "Routing"}, "Accounts -> Routing (1): pass the lookup in"},
          {{"Engine", "Build"}, "Engine -> Build (1): declare a seam"},
          {{"Engine", "ModelAccess"}, "Engine -> ModelAccess (1)"},
          {{"Engine", "Hosting"}, "Engine -> Hosting (1): reach the platform through a port"},
          {{"Accounts", "Engine"}, "a l1 node names a l2 node"},
          {{"Engine", "Build"}, "a l2 node names a l3 node"},
          {{"Accounts", "Routing"}, "equal or higher rank"}
        ] do
      assert Enum.any?(forbidden(%{edge => 1}), &(&1 =~ named)), "#{inspect(edge)}: #{named}"
    end
  end

  @tag subject: "Ops.DomainGraph/forbidden-admits-downward"
  test "edges down the layers and ranks pass" do
    assert forbidden(%{
             {"Build", "Engine"} => 4,
             {"Engine", "Accounts"} => 0,
             {"Routing", "Accounts"} => 1
           }) == []
  end

  @tag subject: "Ops.DomainGraph/baseline-not-empty-names-only"
  test "the baseline is not empty and names only known domains" do
    # A baseline that parsed to an empty map would fail every edge as new.
    baseline =
      repo_root() |> Path.join(@baseline_path) |> File.read!() |> Gatehouse.Graph.Baseline.read()

    assert map_size(baseline) > 0

    nodes = MapSet.new(Ops.DomainGraph.nodes())

    unknown =
      for {{from, to}, _count} <- baseline,
          node <- [from, to],
          not MapSet.member?(nodes, node),
          do: node

    assert unknown == [],
           "#{@baseline_path} names domains #{inspect(Enum.uniq(unknown))}, which " <>
             "`Ops.DomainGraph.nodes/0` does not know about."
  end

  # `platform/FR-001`: a directory with no layer is a directory the platform
  # rule does not measure.
  @tag subject: "Ops.DomainGraph/every-node-has-layer"
  test "every node has a layer" do
    layers = Ops.DomainGraph.layers()
    missing = Enum.reject(Ops.DomainGraph.nodes(), &Map.has_key?(layers, &1))

    assert missing == [],
           "`Ops.DomainGraph.layers/0` has no layer for #{inspect(missing)}; add it to " <>
             "ADR 0008's table and to `@layers`"
  end
end
