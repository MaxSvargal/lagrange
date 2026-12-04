defmodule Lagrange.Loop.HandoffContractTest do
  # protects: coding-loop/FR-807 the brief tells the coder whether the
  # change has a contract.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Handoff, Tasks}

  defp change!(dir, meta, files) do
    root = repo!(dir, %{"c" => %{tasks: "## 1. Work\n\n- [ ] 1.1 Do it\n", meta: meta}})
    for {path, body} <- files, do: write!(root, "openspec/changes/c/" <> path, body)
    root
  end

  defp handoff(root), do: Handoff.build(root, "c", "main", [], nil)

  @tag scenario: "coding-loop/FR-807/S1"
  test "a skip_specs change says it has no contract and no resources", %{dir: dir} do
    root = change!(dir, "status: approved\nskip_specs: true\n", %{})

    text = handoff(root)

    assert Tasks.contract_state(root, "c") == :none_skip_specs
    assert text =~ ~r/^Contract: none \(skip_specs\)$/m
    assert text =~ ~r/^Resources: none$/m
  end

  @tag scenario: "coding-loop/FR-807/S2"
  test "a change with a contract that declares a resource", %{dir: dir} do
    contract = "status: draft\nlevel: platform\nversion: 1\nresources: [App.Stock.Item]\n"
    root = change!(dir, "status: approved\n", %{"contract.yaml" => contract})

    text = handoff(root)

    assert text =~ ~r/^Contract: present$/m
    refute text =~ "Resources: none"
  end

  test "a change with no contract and no skip_specs", %{dir: dir} do
    root = change!(dir, "status: approved\n", %{})

    text = handoff(root)

    assert text =~ ~r/^Contract: none$/m
    assert text =~ ~r/^Resources: none$/m
  end
end
