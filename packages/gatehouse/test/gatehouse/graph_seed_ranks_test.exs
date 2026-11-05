defmodule Gatehouse.GraphSeedRanksTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Graph
  alias Gatehouse.Graph.Ranks

  defp ranked(contexts, proposed) do
    Enum.map(contexts, fn {name, opts} ->
      {name, Keyword.put_new(opts, :rank, proposed[name])}
    end)
  end

  defp rank_findings(contexts, counts) do
    edges = for {{from, to}, n} <- counts, do: {from, to, n}
    for %{rule: "rank"} = finding <- Graph.violations(edges, contexts: contexts), do: finding
  end

  @tag scenario: "verification/FR-997/S1"
  test "a context ranks above the one it names, and the ranks pass the check" do
    contexts = [{"Sales", []}, {"Catalog", []}]
    counts = %{{"Sales", "Catalog"} => 3}

    assert {%{"Sales" => 2, "Catalog" => 1} = proposed, []} = Ranks.seed(contexts, counts)
    assert rank_findings(ranked(contexts, proposed), counts) == []
  end

  @tag scenario: "verification/FR-997/S2"
  test "contexts on a cycle share one rank, and the edges between them break it" do
    contexts = [{"Stock", layer: :l3}, {"Ledgers", layer: :l3}, {"Catalog", layer: :l3}]
    counts = %{{"Stock", "Ledgers"} => 2, {"Ledgers", "Stock"} => 1, {"Stock", "Catalog"} => 4}

    assert {proposed, breaking} = Ranks.seed(contexts, counts)
    assert proposed == %{"Catalog" => 1, "Stock" => 2, "Ledgers" => 2}
    assert breaking == [{"Ledgers", "Stock", 1}, {"Stock", "Ledgers", 2}]
    assert length(rank_findings(ranked(contexts, proposed), counts)) == 2
  end

  @tag scenario: "verification/FR-997/S3"
  test "a hand rank stays, counts for what names it, and an edge into it from below breaks" do
    contexts = [{"Catalog", rank: 5}, {"Sales", []}, {"Pricing", []}]
    counts = %{{"Sales", "Catalog"} => 1, {"Catalog", "Pricing"} => 2, {"Pricing", "Sales"} => 1}

    assert {proposed, breaking} = Ranks.seed(contexts, counts)
    refute Map.has_key?(proposed, "Catalog")
    assert proposed == %{"Sales" => 6, "Pricing" => 7}
    assert breaking == [{"Catalog", "Pricing", 2}]
  end

  @tag subject: "Gatehouse.Graph.Ranks.seed/2/ranks-each-layer-apart"
  test "contexts of different layers rank apart" do
    contexts = [{"Web", layer: :l4}, {"Core", layer: :l3}]

    assert {%{"Web" => 1, "Core" => 1}, []} = Ranks.seed(contexts, %{{"Web", "Core"} => 1})
  end
end
