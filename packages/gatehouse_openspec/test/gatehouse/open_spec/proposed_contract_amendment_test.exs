defmodule Gatehouse.OpenSpec.ProposedContractAmendmentTest do
  # protects: an amendment repeats the rows a person approved (verification/FR-9171)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ProposedContract

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @approved {"coding-loop/FR-042/S1", "openspec/changes/plan/contract/queue_test.exs"}
  @added {"coding-loop/FR-042/S2", "test/applied_test.exs"}

  setup %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")
    put(root, "mix.exs", "defmodule Demo.MixProject do\n  def project, do: [app: :demo]\nend\n")

    change(root, "plan", %{
      "specs/coding-loop/spec.md" => """
      ## ADDED Requirements

      #### Scenario: queued {#coding-loop/FR-042/S1}

      #### Scenario: applied {#coding-loop/FR-042/S2}
      """,
      "tasks.md" => "- [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.\n",
      "contract.yaml" => contract([@approved])
    })
  end

  defp contract(rows) do
    "version: 1\nscenarios:\n" <>
      Enum.map_join(rows, fn {id, test} -> "  - id: #{id}\n    test: #{test}\n    app: demo\n" end)
  end

  defp judged(root, rows) do
    put(root, "openspec/changes/plan/proposed/contract.yaml", contract(rows))
    messages(ProposedContract.findings(root))
  end

  @tag scenario: "verification/FR-9171/S1"
  test "an approved row whose test lies in contract/ is repeated beside a new row",
       %{tmp_dir: root} do
    assert judged(root, [@approved, @added]) == []
  end

  @tag scenario: "verification/FR-9171/S2"
  test "a moved approved row and a new row in contract/ are each named", %{tmp_dir: root} do
    moved = "openspec/changes/plan/contract/other_test.exs"
    assert [finding] = judged(root, [{"coding-loop/FR-042/S1", moved}, @added])
    assert finding =~ "maps coding-loop/FR-042/S1 to test: #{moved}"

    assert [finding] = judged(root, [@approved, {"coding-loop/FR-042/S2", moved}])
    assert finding =~ "maps coding-loop/FR-042/S2 to test: #{moved}"
  end
end
