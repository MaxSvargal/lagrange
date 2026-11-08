Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.RankThePlatformContexts.RanksTest do
  @moduledoc """
  `platform/FR-012/S1` -- an upward reference is reported.
  `platform/FR-012/S2` -- every platform context is ranked.
  `platform/FR-012/S3` -- the platform graph has no upward edge.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../../..", __DIR__)

  defp platform do
    for {name, entry} <- Ops.TestSupport.MeasuredTree.contexts(@root),
        entry[:layer] == :l1,
        into: %{},
        do: {name, entry[:rank]}
  end

  @tag subject: "platform/FR-012/a-reference-to-a-higher-or"
  test "a reference to a higher or equal rank is upward, one to a lower rank is not" do
    counts = %{
      {"Tenancy", "Billing"} => 3,
      {"Billing", "Tenancy"} => 2,
      {"Routing", "Assets"} => 1,
      {"Billing", "Design"} => 4
    }

    ranks = %{"Tenancy" => 1, "Billing" => 5, "Routing" => 6, "Assets" => 6}

    assert Enum.sort(Gatehouse.Graph.Contexts.upward(counts, ranks)) ==
             [{"Routing", "Assets", 1}, {"Tenancy", "Billing", 3}]
  end

  @tag subject: "platform/FR-012/every-l1-context-declares-an-integer"
  test "every L1 context declares an integer rank" do
    ranks = platform()
    assert map_size(ranks) >= 11
    assert Enum.reject(ranks, fn {_name, rank} -> is_integer(rank) end) == []
  end

  @tag subject: "platform/FR-012/no-platform-context-references-one-of"
  test "no platform context references one of equal or higher rank" do
    assert Gatehouse.Graph.Contexts.upward(
             Ops.TestSupport.MeasuredTree.domain_graph(@root),
             platform()
           ) ==
             []
  end
end
