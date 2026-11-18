defmodule Mix.Tasks.Gatehouse.GraphSeedRanksTest do
  use ExUnit.Case, async: true

  # The root the tasks find, scoped to this test in place of its working directory.
  defp in_root(dir, fun) do
    Gatehouse.Config.put_scoped(:root, dir)
    fun.()
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Edges do
    @moduledoc false
    @behaviour Gatehouse.Graph.Source

    @impl true
    def edges(root, _graph), do: root |> Path.join("edges.exs") |> Code.eval_file() |> elem(0)
  end

  defp seed_ranks(dir, contexts, edges) do
    contexts_file = Path.join(dir, "contexts.exs")
    File.write!(contexts_file, inspect(contexts))
    File.write!(Path.join(dir, "edges.exs"), inspect(edges))

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(gates: [], graph: [contexts: "contexts.exs", sources: [Edges]])
    )

    before = File.read!(contexts_file)

    output =
      in_root(dir, fn ->
        Mix.Tasks.Gatehouse.Graph.run(["--seed-ranks"])
        printed()
      end)

    assert File.read!(contexts_file) == before
    output
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> line <> "\n" <> printed()
    after
      0 -> ""
    end
  end

  @tag scenario: "verification/FR-997/S1"
  test "an acyclic graph prints a rank line per context and no breaking edge", %{tmp_dir: dir} do
    output = seed_ranks(dir, [{"Sales", []}, {"Catalog", []}], [{"Sales", "Catalog", 3}])

    assert output =~ ~s("Catalog": rank: 1)
    assert output =~ ~s("Sales": rank: 2)
    refute output =~ "breaking"
  end

  @tag scenario: "verification/FR-997/S2"
  test "a cycle prints one rank for both and each edge between them as breaking", %{
    tmp_dir: dir
  } do
    output =
      seed_ranks(dir, [{"Stock", []}, {"Ledgers", []}], [
        {"Stock", "Ledgers", 2},
        {"Ledgers", "Stock", 1}
      ])

    assert output =~ ~s("Ledgers": rank: 1)
    assert output =~ ~s("Stock": rank: 1)
    assert output =~ ~s{breaking: "Ledgers" -> "Stock" (1)}
    assert output =~ ~s{breaking: "Stock" -> "Ledgers" (2)}
  end

  @tag scenario: "verification/FR-997/S3"
  test "a hand rank is not proposed again, and an edge into it from below breaks", %{
    tmp_dir: dir
  } do
    output =
      seed_ranks(dir, [{"Catalog", [rank: 5]}, {"Sales", []}, {"Pricing", []}], [
        {"Sales", "Catalog", 1},
        {"Catalog", "Pricing", 2},
        {"Pricing", "Sales", 1}
      ])

    refute output =~ ~s("Catalog": rank:)
    assert output =~ ~s("Sales": rank: 6)
    assert output =~ ~s("Pricing": rank: 7)
    assert output =~ ~s{breaking: "Catalog" -> "Pricing" (2)}
  end
end
