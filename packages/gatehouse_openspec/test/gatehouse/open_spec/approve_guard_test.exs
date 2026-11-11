defmodule Gatehouse.OpenSpec.ApproveGuardTest do
  # protects: a change whose delta modifies or removes a listed guard is a person's to approve and records the guards (verification/FR-1188)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  defp delta(verb, id) do
    """
    ## #{verb} Requirements

    ### Requirement: `#{id}` - a thing

    The system SHALL do a thing.

    #### Scenario: it does {##{id}/S1}
    - **WHEN** asked
    - **THEN** it does
    """
  end

  defp draft(root, name, verb, id) do
    change(root, name, %{
      "proposal.md" => @proposal,
      "specs/verification/spec.md" => delta(verb, id)
    })
  end

  defp fixture(root) do
    config(root, [])
    put(root, "openspec/guards.txt", "verification/FR-1002\nverification/FR-1003\n")
    draft(root, "modifies", "MODIFIED", "verification/FR-1002")
    draft(root, "removes", "REMOVED", "verification/FR-1003")
    draft(root, "unlisted", "MODIFIED", "verification/FR-10021")
    draft(root, "added", "ADDED", "verification/FR-1002")
    git_init(root)
    commit(root, "fixture")
  end

  defp status(root, id),
    do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))

  defp approve_task(root, argv) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [{"GATEHOUSE_ACTOR", ""}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-1188/S1"
  test "an orchestrator approval is refused, naming the guard and --by person", %{tmp_dir: root} do
    fixture(root)

    assert {output, status} = approve_task(root, ["modifies", "--by", "orchestrator"])
    assert status != 0
    assert output =~ "verification/FR-1002"
    assert output =~ "--by person"
    assert status(root, "modifies") == "status: draft\n"
  end

  @tag scenario: "verification/FR-1188/S2"
  test "a person approves and each change records its guards", %{tmp_dir: root} do
    fixture(root)

    assert {output, 0} = approve_task(root, ["modifies", "removes"])
    assert output =~ "guards modifies: verification/FR-1002"
    assert output =~ "guards removes: verification/FR-1003"
    assert status(root, "modifies") =~ "status: approved"
    assert status(root, "modifies") =~ "guards: [verification/FR-1002]"
    assert status(root, "removes") =~ "guards: [verification/FR-1003]"
  end

  @tag scenario: "verification/FR-1188/S3"
  test "the orchestrator approves a change outside the list, printing no guard", %{
    tmp_dir: root
  } do
    fixture(root)

    assert {output, 0} = approve_task(root, ["unlisted", "added", "--by", "orchestrator"])
    assert output =~ "approved unlisted"
    assert output =~ "approved added"
    refute output =~ "guards"
    refute status(root, "unlisted") =~ "guards"
  end
end
