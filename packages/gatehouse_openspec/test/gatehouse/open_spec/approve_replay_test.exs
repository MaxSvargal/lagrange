defmodule Gatehouse.OpenSpec.ApproveReplayTest do
  # protects: verification/FR-9156 the readonly step passes what an approval wrote
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve
  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes in demo.\n"
  @delta """
  ## ADDED Requirements

  ### Requirement: `fixture-orders/FR-001` - an order ships

  The order SHALL ship.

  #### Scenario: shipped {#fixture-orders/FR-001/S1}
  - **WHEN** an order settles
  - **THEN** it ships
  """
  @tasks "## 1. Work\n\n- [ ] 1.1 Ship the order. {tokens: 1000}\n"
  @contract "scenarios:\n  - id: fixture-orders/FR-001/S1\n    test: test/a_test.exs\n    app: demo\n"
  @archived "openspec/changes/archive/2026-12-01-old/contract.yaml"

  @readonly [
    "openspec/changes/*/.openspec.yaml",
    "openspec/changes/*/contract.yaml",
    "openspec/changes/archive/**"
  ]

  defp repo!(root) do
    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [proposed_contract: "proposed/contract.yaml"],
        readonly: @readonly
      )
    )

    change(root, "c", %{
      "proposal.md" => @proposal,
      "specs/orders/spec.md" => @delta,
      "tasks.md" => @tasks,
      "proposed/contract.yaml" => @contract
    })

    put(root, @archived, "scenarios: []\n")
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b work))
  end

  defp approve!(root, opts) do
    assert {:ok, %{approved: ["c"]}} =
             Approve.approve(
               root,
               ["c"],
               [actor: :person, person: "Nobody <n@example.com>"] ++ opts
             )
  end

  defp readonly(root), do: Readonly.run(root, base: "main", actor: :agent)

  @tag scenario: "verification/FR-9156/S1"
  test "a genuine approval commit passes", %{tmp_dir: root} do
    repo!(root)
    approve!(root, commit: true)

    assert File.read!(Path.join(root, "openspec/changes/c/contract.yaml")) == @contract
    assert readonly(root) == :ok
  end

  @tag scenario: "verification/FR-9156/S2"
  test "an approval commit with an extra contract edit blocks naming the path", %{tmp_dir: root} do
    repo!(root)
    approve!(root, [])
    put(root, "openspec/changes/c/contract.yaml", String.replace(@contract, "demo", "other"))
    commit(root, "Approve c\n\nApproved-By: person")

    assert {:error, text} = readonly(root)
    assert text =~ "openspec/changes/c/contract.yaml: added"
    refute text =~ ".openspec.yaml"
  end

  @tag scenario: "verification/FR-9156/S3"
  test "an approval commit touching an archived change blocks naming the file", %{tmp_dir: root} do
    repo!(root)
    approve!(root, [])
    put(root, @archived, "scenarios: [x]\n")
    commit(root, "Approve c\n\nApproved-By: orchestrator")

    assert {:error, text} = readonly(root)
    assert text =~ "#{@archived}: modified"
    refute text =~ "openspec/changes/c/"
  end

  @tag scenario: "verification/FR-9156/S4"
  test "an orchestrator's approval passes", %{tmp_dir: root} do
    repo!(root)
    approve!(root, by: :orchestrator, commit: true)

    assert System.cmd("git", ~w(log -1 --format=%B), cd: root) |> elem(0) =~
             "Approved-By: orchestrator"

    assert readonly(root) == :ok
  end
end
