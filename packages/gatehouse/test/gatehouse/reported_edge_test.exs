# protects: testing/FR-059/S4 -- a domain edge over its baseline is reported, never failing the gate
defmodule Gatehouse.ReportedEdgeTest do
  use ExUnit.Case, async: false
  # Sync: node_global -- the graph task finds `.gatehouse.exs` from the working directory.

  alias Gatehouse.Gates

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Edges do
    @moduledoc false
    @behaviour Gatehouse.Graph.Source

    @impl true
    def edges(root, _graph), do: root |> Path.join("edges.exs") |> Code.eval_file() |> elem(0)
  end

  @tag scenario: "testing/FR-059/S4"
  test "a domain edge over its baseline is reported", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "contexts.exs"), inspect([{"Sales", []}, {"Catalog", []}]))
    File.write!(Path.join(dir, "edges.exs"), inspect([{"Sales", "Catalog", 3}]))
    File.write!(Path.join(dir, "graph.baseline"), "Sales\tCatalog\t1\n")

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(
        gates: [],
        graph: [contexts: "contexts.exs", baseline: "graph.baseline", sources: [Edges]]
      )
    )

    step = %{Gatehouse.Steps.step(:graph) | needs: []}

    assert {%{status: :warned, message: message}, {:warned, "graph"}} =
             File.cd!(dir, fn ->
               [result] = Gates.run([step])
               {result, Gates.report("precommit", [result])}
             end)

    assert message =~ "Sales to Catalog carries 3, the baseline 1"
  end
end
