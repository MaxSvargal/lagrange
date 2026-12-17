defmodule Gatehouse.OpenSpec.ProposedContractTest do
  # protects: a proposed contract parses, lists only its change's delta scenarios and every one its tasks verify (verification/FR-1033)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ProposedContract

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @plan_delta """
  ## ADDED Requirements

  ### Requirement: `coding-loop/FR-042` an update is queued

  The loop SHALL queue an update.

  #### Scenario: queued {#coding-loop/FR-042/S1}
  - **WHEN** an update arrives
  - **THEN** it is queued

  #### Scenario: applied {#coding-loop/FR-042/S2}
  - **WHEN** the run ends
  - **THEN** the update applies
  """

  @other_delta """
  ## ADDED Requirements

  ### Requirement: `coding-loop/FR-041` another change's requirement

  The loop SHALL do another thing.

  #### Scenario: elsewhere {#coding-loop/FR-041/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  @proposed "openspec/changes/plan/proposed/contract.yaml"

  setup %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml", trees: [".", "packages"])

    put(
      root,
      "mix.exs",
      "defmodule Loop.MixProject do\n  def project, do: [app: :lagrange_loop]\nend\n"
    )

    # The id S1 lists is held, but not by `plan`: by another open change's
    # delta and by the living specs.
    change(root, "other", %{"specs/coding-loop/spec.md" => @other_delta})
    put(root, "openspec/specs/coding-loop/spec.md", @other_delta)
    :ok
  end

  defp plan(root, tasks, contract) do
    files = %{"specs/coding-loop/spec.md" => @plan_delta, "tasks.md" => tasks}
    files = if contract, do: Map.put(files, "proposed/contract.yaml", contract), else: files
    change(root, "plan", files)
  end

  defp contract(entries) do
    rows =
      Enum.map_join(entries, fn
        {id, nil} -> "  - id: #{id}\n    app: lagrange_loop\n"
        {id, test} -> "  - id: #{id}\n    test: #{test}\n    app: lagrange_loop\n"
      end)

    "status: draft\nlevel: platform\nversion: 1\n\nrequires: []\n\nresources: []\n\nscenarios:\n" <>
      rows
  end

  defp entries(ids), do: Enum.map(ids, &{&1, "test/lagrange/loop/update_test.exs"})

  @tag scenario: "verification/FR-1033/S1"
  test "an id the change's deltas do not hold fails naming the change, the file and the id, though another change holds it",
       %{tmp_dir: root} do
    plan(
      root,
      "- [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.\n",
      contract(entries(~w(coding-loop/FR-042/S1 coding-loop/FR-041/S1)))
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.file == @proposed
    assert [message] = messages([finding])
    assert message =~ "plan"
    assert message =~ "proposed/contract.yaml"
    assert message =~ "coding-loop/FR-041/S1"
  end

  @tag scenario: "verification/FR-1033/S2"
  test "a scenario tasks.md verifies from the deltas and the contract omits fails naming it",
       %{tmp_dir: root} do
    plan(
      root,
      """
      - [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.
      - [ ] 1.2 Apply it; verify `coding-loop/FR-042/S2`, as `verification/FR-1003/S1` reads the actor.
      """,
      contract(entries(~w(coding-loop/FR-042/S1)))
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.file == @proposed
    assert finding.message =~ "plan"
    assert finding.message =~ "coding-loop/FR-042/S2"
    refute finding.message =~ "FR-1003"
  end

  @tag scenario: "verification/FR-1033/S3"
  test "an entry with no test: fails naming the change and the entry; a draft with no proposed contract passes",
       %{tmp_dir: root} do
    plan(
      root,
      "- [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.\n",
      contract([{"coding-loop/FR-042/S1", nil}])
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.file == @proposed
    assert finding.message =~ "plan"
    assert finding.message =~ "scenarios entry 1 (coding-loop/FR-042/S1)"
    assert finding.message =~ "`test:`"

    File.rm_rf!(Path.join(root, "openspec/changes/plan/proposed"))
    assert ProposedContract.findings(root) == []
  end

  test "a contract that is not YAML, or whose scenarios: is not a list, fails naming the change",
       %{tmp_dir: root} do
    plan(root, "", "scenarios: [unclosed\n")
    assert [finding] = ProposedContract.findings(root)
    assert finding.message =~ "plan"
    assert finding.message =~ "does not parse as YAML"

    plan(root, "", "scenarios: coding-loop/FR-042/S1\n")
    assert [finding] = ProposedContract.findings(root)
    assert finding.message =~ "`scenarios:` holds"
  end

  test "a complete proposed contract passes, and without proposed_contract: nothing is read",
       %{tmp_dir: root} do
    plan(
      root,
      "- [x] 1.1 Queue and apply; verify `coding-loop/FR-042/S1` and `coding-loop/FR-042/S2`.\n",
      contract(entries(~w(coding-loop/FR-042/S1 coding-loop/FR-042/S2)))
    )

    assert ProposedContract.findings(root) == []

    plan(root, "", contract(entries(~w(coding-loop/FR-041/S1))))
    config(root, [])
    assert ProposedContract.findings(root) == []
  end

  @tag scenario: "verification/FR-1046/S3"
  test "an app no project holds and no task line names fails naming it; an app a task creates passes",
       %{tmp_dir: root} do
    plan(
      root,
      """
      - [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.
      - [ ] 2.1 Create `packages/lagrange_new`; verify `coding-loop/FR-042/S2`.
      """,
      """
      scenarios:
        - id: coding-loop/FR-042/S1
          test: test/lagrange/nowhere_test.exs
          app: lagrange_nowhere
        - id: coding-loop/FR-042/S2
          test: test/lagrange/new_test.exs
          app: lagrange_new
      """
    )

    put(
      root,
      "openspec/changes/plan/proposal.md",
      "## Why\n\nIt names lagrange_nowhere in prose only.\n"
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.file == @proposed
    assert finding.message =~ "plan"
    assert finding.message =~ "lagrange_nowhere"
    refute finding.message =~ "lagrange_new"
  end

  test "a test: path outside test/ or not ending in _test.exs fails naming the entry",
       %{tmp_dir: root} do
    plan(
      root,
      "- [ ] 1.1 Queue and apply; verify `coding-loop/FR-042/S1` and `coding-loop/FR-042/S2`.\n",
      contract([
        {"coding-loop/FR-042/S1", "lib/lagrange/loop/update.ex"},
        {"coding-loop/FR-042/S2", "test/lagrange/loop/update_test.exs"}
      ])
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.message =~ "coding-loop/FR-042/S1"
    assert finding.message =~ "lib/lagrange/loop/update.ex"
  end

  test "without an app only root test paths qualify", %{tmp_dir: root} do
    plan(root, "", """
    scenarios:
      - id: coding-loop/FR-042/S1
        test: test/suite/update_test.exs
      - id: coding-loop/FR-042/S2
        test: packages/lagrange_loop/test/update_test.exs
    """)

    assert {["plan"], [finding]} = ProposedContract.diff(root, [@proposed])
    assert finding.message =~ "coding-loop/FR-042/S2"
    assert finding.message =~ "packages/lagrange_loop/test/update_test.exs"
  end

  test "a test: path under the entry's own app's packages/<app>/ passes as test/",
       %{tmp_dir: root} do
    plan(
      root,
      "- [ ] 1.1 Queue and apply; verify `coding-loop/FR-042/S1` and `coding-loop/FR-042/S2`.\n",
      contract([
        {"coding-loop/FR-042/S1", "packages/lagrange_loop/test/lagrange/loop/update_test.exs"},
        {"coding-loop/FR-042/S2", "test/lagrange/loop/update_test.exs"}
      ])
    )

    assert ProposedContract.findings(root) == []
  end

  test "a test: path under another app's packages/<app>/ fails naming the entry",
       %{tmp_dir: root} do
    plan(
      root,
      "- [ ] 1.1 Queue and apply; verify `coding-loop/FR-042/S1` and `coding-loop/FR-042/S2`.\n",
      contract([
        {"coding-loop/FR-042/S1", "packages/lagrange_host/test/lagrange/loop/update_test.exs"},
        {"coding-loop/FR-042/S2", "test/lagrange/loop/update_test.exs"}
      ])
    )

    assert [finding] = ProposedContract.findings(root)
    assert finding.message =~ "coding-loop/FR-042/S1"
    assert finding.message =~ "packages/lagrange_host/test/lagrange/loop/update_test.exs"
  end

  test "mix gatehouse.openspec.check runs the check" do
    assert ProposedContract in Gatehouse.OpenSpec.checks()
  end
end
