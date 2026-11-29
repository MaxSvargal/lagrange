defmodule Gatehouse.OpenSpec.UnreservedIdsTest do
  # protects: precommit flags a requirement id a branch adds and nobody reserved, and names the claim command (verification/FR-1160)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{IdClaims, IdNext, UnreservedIds}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp fixture!(root, remote? \\ false) do
    repo = Path.join(root, "repo")
    config(repo, [])

    put(
      repo,
      "openspec/specs/verification/spec.md",
      "### Requirement: `verification/FR-010` Thing\n"
    )

    put(repo, "openspec/changes/README.md", "changes\n")
    git_init(repo)
    commit(repo, "fixture")

    if remote? do
      remote = Path.join(root, "remote.git")
      git(root, ["init", "-b", "main", "-q", "--bare", remote])
      git(repo, ["remote", "add", "server", remote])
      git(repo, ["push", "-q", "server", "main"])
    end

    git(repo, ["checkout", "-q", "-b", "lane"])
    repo
  end

  defp add_change!(repo, verb \\ "ADDED", id \\ "verification/FR-011") do
    put(
      repo,
      "openspec/changes/c/specs/verification/spec.md",
      "## #{verb} Requirements\n\n### Requirement: `#{id}` A thing\n\nIt SHALL.\n"
    )

    put(repo, "openspec/changes/c/.openspec.yaml", "status: draft\n")
    commit(repo, "draft c")
  end

  @tag scenario: "verification/FR-1160/S1"
  test "a hand-picked id is flagged with the claim command", %{tmp_dir: root} do
    repo = fixture!(root, true)
    add_change!(repo)

    assert [finding] = UnreservedIds.findings(repo, actor: :agent)
    assert finding.message =~ "mix gatehouse.openspec.id_next --claim verification/FR-011"
    refute finding.advisory
  end

  @tag scenario: "verification/FR-1160/S6"
  test "a person or a clone with no remote gets an advisory finding", %{tmp_dir: root} do
    repo = fixture!(root, true)
    add_change!(repo)
    assert [%{advisory: true}] = UnreservedIds.findings(repo, actor: :person)

    git(repo, ["remote", "remove", "server"])
    assert [%{advisory: true}] = UnreservedIds.findings(repo, actor: :agent)
  end

  @tag scenario: "verification/FR-1160/S2"
  test "an id id_next printed for the branch is clean", %{tmp_dir: root} do
    repo = fixture!(root)
    assert {:ok, ["verification/FR-011"]} = IdNext.reserve("verification", 1, repo)
    add_change!(repo)

    assert UnreservedIds.findings(repo) == []
  end

  @tag scenario: "verification/FR-1160/S3"
  test "an id another branch claimed names the holder and the next free id", %{tmp_dir: root} do
    repo = fixture!(root, true)
    assert IdClaims.claim(repo, "server", "verification/FR-011", "other") == :ok
    add_change!(repo)

    assert [finding] = UnreservedIds.findings(repo, actor: :agent)
    refute finding.advisory
    assert finding.message =~ "reserved by other"
    assert finding.message =~ "verification/FR-012"
  end

  @tag scenario: "verification/FR-1160/S4"
  test "an id the base already declares is not reported", %{tmp_dir: root} do
    repo = fixture!(root)
    add_change!(repo, "MODIFIED", "verification/FR-010")

    assert UnreservedIds.findings(repo) == []
  end

  @tag scenario: "verification/FR-1160/S5"
  test "a remote that does not answer makes the finding advisory", %{tmp_dir: root} do
    repo = fixture!(root, true)
    File.rm_rf!(Path.join(root, "remote.git"))
    add_change!(repo)

    assert [finding] = UnreservedIds.findings(repo, actor: :agent)
    assert finding.advisory
    assert finding.message =~ "mix gatehouse.openspec.id_next --claim verification/FR-011"
  end

  @tag scenario: "verification/FR-1160/S3"
  test "an id of a lane this branch was cut from is not reported", %{tmp_dir: root} do
    repo = fixture!(root, true)
    git(repo, ["checkout", "-q", "-b", "other"])
    add_change!(repo)
    assert IdClaims.claim(repo, "server", "verification/FR-011", "other") == :ok
    git(repo, ["checkout", "-q", "-b", "lane2"])

    assert UnreservedIds.findings(repo) == []
  end
end
