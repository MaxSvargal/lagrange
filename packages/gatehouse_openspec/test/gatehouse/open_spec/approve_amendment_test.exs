defmodule Gatehouse.OpenSpec.ApproveAmendmentTest do
  # protects: an in-progress change's proposed contract is approved as an amendment or after the fact, with every other check kept (verification/FR-1108)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag :tmp_dir

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes, tested in the `demo` app.
  """

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1108` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1108/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  @ticked "## 1. A\n\n- [x] 1.1 Done.\n"
  @old "scenarios:\n  - id: verification/FR-1108/S1\n    test: test/old_test.exs\n    app: demo\n"
  @new "scenarios:\n  - id: verification/FR-1108/S1\n    test: test/new_test.exs\n    app: demo\n"

  defp work(root, id, files \\ %{}, yaml \\ "status: in-progress\n") do
    change(
      root,
      id,
      Map.merge(
        %{
          ".openspec.yaml" => yaml,
          "proposal.md" => @proposal,
          "specs/verification/spec.md" => @spec_delta,
          "tasks.md" => @ticked,
          "proposed/contract.yaml" => @new
        },
        files
      )
    )
  end

  defp setup_tree(root, build) do
    config(root, proposed_contract: "proposed/contract.yaml")
    build.()
    git_init(root)
    commit(root, "fixture")
  end

  defp yaml(root, id), do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))
  defp contract(root, id), do: File.read!(Path.join(root, "openspec/changes/#{id}/contract.yaml"))

  defp message(root) do
    {out, 0} = System.cmd("git", ~w(log -1 --format=%B), cd: root)
    out
  end

  defp status(root) do
    {out, 0} = System.cmd("git", ~w(status --porcelain), cd: root)
    out
  end

  @tag scenario: "verification/FR-1108/S1"
  test "a proposed contract replaces the contract of a change at work and leaves its status", %{
    tmp_dir: root
  } do
    setup_tree(root, fn -> work(root, "a", %{"contract.yaml" => @old}) end)

    assert {:ok, %{approved: ["a"], refused: [], commit: sha, kinds: %{"a" => :amendment}}} =
             Approve.approve(root, ~w(a), commit: true, actor: :person)

    assert is_binary(sha)
    assert contract(root, "a") == @new
    refute File.exists?(Path.join(root, "openspec/changes/a/proposed"))
    assert yaml(root, "a") == "status: in-progress\n"
    assert message(root) =~ "Approval-Kind: amendment\n"
    assert message(root) =~ "Approved-By: person\n"
    assert status(root) == ""
  end

  @tag scenario: "verification/FR-1108/S2"
  test "a change done without an approved contract is approved after the fact", %{tmp_dir: root} do
    setup_tree(root, fn -> work(root, "a") end)

    assert {:ok, %{approved: ["a"], kinds: %{"a" => :retroactive}}} =
             Approve.approve(root, ~w(a), commit: true, actor: :person, by: :orchestrator)

    assert contract(root, "a") == @new
    assert yaml(root, "a") == "status: in-progress\n"
    assert message(root) =~ "Approval-Kind: retroactive\n"
    assert message(root) =~ "Approved-By: orchestrator\n"
  end

  @tag scenario: "verification/FR-1108/S3"
  test "a proposed contract the check refuses is named and nothing moves", %{tmp_dir: root} do
    bad = "scenarios:\n  - id: verification/FR-1108/S9\n    test: test/a_test.exs\n"

    setup_tree(root, fn ->
      work(root, "a", %{"contract.yaml" => @old, "proposed/contract.yaml" => bad})
    end)

    assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
             Approve.approve(root, ~w(a), actor: :person)

    assert reason =~ "proposed contract:"
    assert reason =~ "verification/FR-1108/S9"
    assert contract(root, "a") == @old
    assert File.regular?(Path.join(root, "openspec/changes/a/proposed/contract.yaml"))
  end

  @tag scenario: "verification/FR-1108/S3"
  test "a change the validator refuses is left as it was", %{tmp_dir: root} do
    setup_tree(root, fn ->
      work(root, "a", %{"contract.yaml" => @old, "specs/verification/spec.md" => "not a delta\n"})
    end)

    assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
             Approve.approve(root, ~w(a), actor: :person)

    assert reason =~ "openspec validate --strict"
    assert contract(root, "a") == @old
  end

  @tag scenario: "verification/FR-1108/S3"
  test "the orchestrator leaves a critical change at work to the person", %{tmp_dir: root} do
    setup_tree(root, fn ->
      work(root, "a", %{"contract.yaml" => @old}, "status: in-progress\nblast_radius: critical\n")
    end)

    assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
             Approve.approve(root, ~w(a), actor: :person, by: :orchestrator)

    assert reason =~ "the person's to decide"
    assert contract(root, "a") == @old

    assert {:ok, %{approved: ["a"], kinds: %{"a" => :amendment}}} =
             Approve.approve(root, ~w(a), actor: :person)
  end

  @tag scenario: "verification/FR-1108/S3"
  test "an agent never approves an amendment", %{tmp_dir: root} do
    setup_tree(root, fn -> work(root, "a", %{"contract.yaml" => @old}) end)

    assert {:error, "GATEHOUSE_ACTOR is agent" <> _} =
             Approve.approve(root, ~w(a), actor: :agent)

    assert contract(root, "a") == @old
  end

  @tag scenario: "verification/FR-1108/S4"
  test "a change at work with no proposed contract, or past its work, has nothing to approve", %{
    tmp_dir: root
  } do
    setup_tree(root, fn ->
      work(root, "bare", %{"contract.yaml" => @old})
      File.rm!(Path.join(root, "openspec/changes/bare/proposed/contract.yaml"))
      work(root, "done", %{"contract.yaml" => @old}, "status: verified\n")
    end)

    assert {:ok, %{approved: [], refused: refused}} =
             Approve.approve(root, ~w(bare done), actor: :person)

    refused = Map.new(refused)
    assert refused["bare"] == "is in-progress; only a draft is approved"
    assert refused["done"] =~ ~r/^(is verified; only a draft is approved|status check: )/
    assert yaml(root, "bare") == "status: in-progress\n"
  end

  @tag scenario: "verification/FR-1108/S5"
  test "the check run names the kind and writes nothing", %{tmp_dir: root} do
    setup_tree(root, fn -> work(root, "a", %{"contract.yaml" => @old}) end)

    assert {:ok, %{approved: ["a"], commit: nil, kinds: %{"a" => :amendment}}} =
             Approve.approve(root, ~w(a), check: true, commit: false, by: :orchestrator)

    assert contract(root, "a") == @old
    assert status(root) == ""
  end

  test "a draft's approval carries no kind trailer", %{tmp_dir: root} do
    setup_tree(root, fn ->
      work(root, "a", %{"tasks.md" => "## 1. A\n\n- [ ] 1.1 Todo.\n"}, "status: draft\n")
    end)

    assert {:ok, %{approved: ["a"], kinds: %{"a" => :initial}}} =
             Approve.approve(root, ~w(a), commit: true, actor: :person)

    refute message(root) =~ "Approval-Kind"
    assert yaml(root, "a") == "status: approved\n"
  end
end
