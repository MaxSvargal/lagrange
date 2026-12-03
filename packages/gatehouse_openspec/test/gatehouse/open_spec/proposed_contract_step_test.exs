defmodule Gatehouse.OpenSpec.ProposedContractStepTest do
  # protects: a proposed contract is checked on the commit that changes it (verification/FR-1046)
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ProposedContract

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @delta """
  ## ADDED Requirements

  ### Requirement: `coding-loop/FR-042` an update is queued

  The loop SHALL queue an update.

  #### Scenario: queued {#coding-loop/FR-042/S1}
  - **WHEN** an update arrives
  - **THEN** it is queued
  """

  @other_delta """
  ## ADDED Requirements

  ### Requirement: `coding-loop/FR-043` an update is applied

  The loop SHALL apply an update.

  #### Scenario: applied {#coding-loop/FR-043/S1}
  - **WHEN** the run ends
  - **THEN** the update applies
  """

  @wrong "openspec/changes/plan/proposed/contract.yaml"

  setup %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")

    put(
      root,
      "mix.exs",
      "defmodule Demo.MixProject do\n  def project, do: [app: :lagrange_loop]\nend\n"
    )

    change(root, "plan", %{
      "specs/coding-loop/spec.md" => @delta,
      "tasks.md" => "- [ ] 1.1 Queue an update; verify `coding-loop/FR-042/S1`.\n",
      "proposed/contract.yaml" =>
        contract(~w(coding-loop/FR-042/S1 fixture-coding-loop/FR-099/S1))
    })

    change(root, "other", %{
      "specs/coding-loop/spec.md" => @other_delta,
      "tasks.md" => "- [ ] 1.1 Apply an update; verify `coding-loop/FR-043/S1`.\n",
      "proposed/contract.yaml" => contract(~w(coding-loop/FR-043/S1))
    })

    shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(shell) end)
    :ok
  end

  defp contract(ids) do
    rows =
      Enum.map_join(ids, fn id ->
        "  - id: #{id}\n    test: test/lagrange/loop/update_test.exs\n    app: lagrange_loop\n"
      end)

    "status: draft\nlevel: platform\nversion: 1\n\nrequires: []\n\nresources: []\n\nscenarios:\n" <>
      rows
  end

  defp read_line do
    assert_received {:mix_shell, :info, [line]}
    line
  end

  test "the extension adds the step to precommit only while proposed_contract: names a path",
       %{tmp_dir: root} do
    assert [%Gatehouse.Step{name: "proposed_contract", fix: {:edit, _}}] =
             Gatehouse.OpenSpec.steps(:precommit, root)

    assert Gatehouse.OpenSpec.steps(:prepush, root) == []

    config(root, [])
    assert Gatehouse.OpenSpec.steps(:precommit, root) == []
  end

  @tag scenario: "verification/FR-1046/S1"
  test "a commit that changes a wrong proposed contract fails naming the change, the file and the id",
       %{tmp_dir: root} do
    assert {:error, text} = ProposedContract.run(root, MapSet.new([@wrong]))
    assert text =~ "plan"
    assert text =~ "proposed/contract.yaml"
    assert text =~ "fixture-coding-loop/FR-099/S1"
    assert read_line() =~ "1 change read"

    for path <- [
          "openspec/changes/plan/specs/coding-loop/spec.md",
          "openspec/changes/plan/tasks.md"
        ] do
      assert {:error, text} = ProposedContract.run(root, MapSet.new([path]))
      assert text =~ "fixture-coding-loop/FR-099/S1", "#{path} did not read the change"
    end
  end

  @tag scenario: "verification/FR-1046/S2"
  test "a diff that changes only another, valid draft reads that one change and passes",
       %{tmp_dir: root} do
    touched = MapSet.new(["openspec/changes/other/specs/coding-loop/spec.md", "lib/a.ex"])

    assert ProposedContract.run(root, touched) == :ok
    assert read_line() =~ "proposed_contract: 1 change read"
    assert ProposedContract.diff(root, touched) == {["other"], []}

    assert {[], []} = ProposedContract.diff(root, MapSet.new(["lib/a.ex"]))
    assert {read, [_ | _]} = ProposedContract.diff(root, :all)
    assert Enum.sort(read) == ["other", "plan"]
  end
end
