defmodule Gatehouse.ReportedOverflowTest do
  @moduledoc """
  `testing/FR-059`: a ceiling or baseline overflow is printed as a finding,
  ends its step `warned` and leaves the gate passing.
  """
  use ExUnit.Case, async: false
  # Sync: node_global -- the graph task finds `.gatehouse.exs` from the working directory.

  # protects: testing/FR-059 -- an overflow shows in the summary and never blocks the gate

  alias Gatehouse.{Gates, Step}
  alias Gatehouse.Tests.{Speed, SuiteChecks}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Edges do
    @moduledoc false
    @behaviour Gatehouse.Graph.Source

    @impl true
    def edges(root, _graph), do: root |> Path.join("edges.exs") |> Code.eval_file() |> elem(0)
  end

  defp gate(step) do
    [result] = Gates.run([step])
    {result, Gates.report("precommit", [result])}
  end

  defp tree(dir, ceiling) do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "test/shop_test.exs"), """
    defmodule ShopTest do
      use ExUnit.Case, async: true

      @tag subject: "shop/a-basket-holds-a-line"
      test "a basket holds a line", do: assert(true)
    end
    """)

    File.write!(Path.join(dir, "test.ceiling"), ceiling)
  end

  defp suite_step(name, findings) do
    %Step{
      name: name,
      run: fn _argv ->
        {hard, reported} = SuiteChecks.split(findings)
        if hard != [], do: Mix.raise(Enum.map_join(hard, "\n", & &1.detail))
        Gates.reported(Enum.map(reported, & &1.detail))
      end,
      fix: {:edit, "the row above"}
    }
  end

  @tag scenario: "testing/FR-059/S1"
  test "an app's counts over their rows are reported", %{tmp_dir: dir} do
    tree(dir, "lines 1\nwall 10\n")

    findings =
      for({:ceiling, finding} <- SuiteChecks.report(dir), do: finding) ++
        Speed.speed([%{file: "test/shop_test.exs", ms: 3_000, slow: nil}],
          budget_s: 10,
          wall_s: 3
        )

    assert {%{status: :warned, message: message}, {:warned, "product_tests"}} =
             gate(suite_step("product_tests", findings))

    assert message =~ ~r/lines \d+ > 1 in/
    assert message =~ "test/shop_test.exs took 3.0 s with no `slow:` reason"
  end

  @tag scenario: "testing/FR-059/S2"
  test "a package's counts over their rows are reported", %{tmp_dir: dir} do
    tree(dir, "lines 1\n")
    findings = for {_check, finding} <- SuiteChecks.report(dir), do: finding

    assert [%{report: true}] = findings

    assert {%{status: :warned, message: message}, {:warned, "package_tests"}} =
             gate(suite_step("package_tests", findings))

    assert message =~ ~r/lines \d+ > 1 in/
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
             File.cd!(dir, fn -> gate(step) end)

    assert message =~ "Sales to Catalog carries 3, the baseline 1"
  end
end
