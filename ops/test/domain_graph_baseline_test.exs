Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../..", __DIR__))

defmodule Lagrange.DomainGraphBaselineTest do
  @moduledoc """
  The layer rules over the domain reference graph, on fixture graphs, and a
  baseline that names only known nodes. The measured tree is the
  `domain_graph` precommit step's (`verification/FR-043`).
  """
  use ExUnit.Case, async: true

  @baseline_path "ops/baselines/domain_graph.tsv"

  defp repo_root, do: Path.expand("../..", __DIR__)

  @layers %{"Tenancy" => :l1, "Accounts" => :l1, "Engine" => :l2, "Product" => :l3}
  @ranks %{"Tenancy" => 1, "Accounts" => 2}

  defp forbidden(counts), do: Ops.DomainGraph.forbidden(counts, @layers, @ranks)

  @tag subject: "Ops.DomainGraph/forbidden-names-each-rule"
  test "each rule names its edge whatever the baseline admits" do
    for {edge, named} <- [
          {{"Engine", "ModelAccess"}, "Engine -> ModelAccess (1)"},
          {{"Engine", "Tenancy"}, "Engine -> Tenancy (1): reach the platform through a port"},
          {{"Accounts", "Engine"}, "a l1 node names a l2 node"},
          {{"Engine", "Product"}, "a l2 node names a l3 node"},
          {{"Tenancy", "Accounts"}, "equal or higher rank"}
        ] do
      assert Enum.any?(forbidden(%{edge => 1}), &(&1 =~ named)), "#{inspect(edge)}: #{named}"
    end
  end

  @tag subject: "Ops.DomainGraph/forbidden-admits-downward"
  test "edges down the layers and ranks pass" do
    assert forbidden(%{
             {"Product", "Engine"} => 4,
             {"Engine", "Accounts"} => 0,
             {"Accounts", "Tenancy"} => 1
           }) == []
  end

  @tag subject: "Ops.DomainGraph/measured-tree-within-rules"
  test "the measured tree is not empty, breaks no rule and stays within the baseline" do
    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())

    baseline =
      repo_root() |> Path.join(@baseline_path) |> File.read!() |> Gatehouse.Graph.Baseline.read()

    assert map_size(measured) > 0
    assert Ops.DomainGraph.forbidden(measured) == []
    assert {[], _under} = Ops.DomainGraph.check(baseline, measured)
  end

  @tag subject: "Ops.ContextExports/measured-tree-at-ceilings"
  test "the packages name other contexts and each context sits at its ceiling" do
    declaration = Ops.ContextExports.contexts(repo_root())

    assert Ops.ContextExports.measure(repo_root(), Map.keys(declaration)) != []

    assert Ops.ContextExports.ceiling_drift(declaration, Ops.ContextExports.ceilings(repo_root())) ==
             []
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
