defmodule Gatehouse.OpenSpec.ApproveBatchCommitTest do
  # protects: verification/FR-9172 one approval of several changes is one commit and one gate run, checked in advance
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes in demo.\n"

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "repo")
    config(root, proposed_contract: "proposed/contract.yaml")
    git_init(root)
    commit(root, "base")
    %{root: root, runs: Path.join(tmp, "runs")}
  end

  defp propose(root, id, n) do
    change(root, id, %{
      "proposal.md" => @proposal,
      "specs/orders/spec.md" => """
      ## ADDED Requirements

      ### Requirement: `fixture-orders/FR-00#{n}` - an order ships

      The order SHALL ship.

      #### Scenario: shipped {#fixture-orders/FR-00#{n}/S1}
      - **WHEN** an order settles
      - **THEN** it ships
      """,
      "tasks.md" => "## 1. Work\n\n- [ ] 1.1 Ship the order. {tokens: 1000}\n",
      "proposed/contract.yaml" =>
        "scenarios:\n  - id: fixture-orders/FR-00#{n}/S1\n    test: test/a_test.exs\n    app: demo\n"
    })
  end

  # A hook that counts its runs and refuses while `red`, a shell test over `$n`, the
  # number of contracts in the index, holds.
  defp hook(root, runs, red) do
    path = Path.join(root, ".git/hooks/pre-commit")

    put(root, ".git/hooks/pre-commit", """
    #!/bin/sh
    echo run >> '#{runs}'
    n=$(git ls-files 'openspec/changes/*/contract.yaml' | grep -vc /proposed/)
    if #{red}; then echo "the gate counts $n contracts"; exit 1; fi
    """)

    File.chmod!(path, 0o755)
  end

  defp out(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  defp state(root),
    do:
      {out(root, ~w(status --porcelain -uall)), out(root, ~w(for-each-ref)),
       out(root, ~w(rev-parse HEAD))}

  defp files(root, commit),
    do:
      root
      |> out(~w(show --no-renames --name-only --format= #{commit}))
      |> String.split("\n", trim: true)

  defp approve(root, ids),
    do: Approve.approve(root, ids, commit: true, actor: :person)

  defp check(root, ids) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", #{inspect(ids ++ ["--check"])})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [{"GATEHOUSE_ACTOR", ""}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-9172/S1"
  test "a gate red until all three are approved runs once, on one commit", ctx do
    %{root: root, runs: runs} = ctx
    for {id, n} <- [{"a", 1}, {"b", 2}, {"c", 3}], do: propose(root, id, n)
    hook(root, runs, "[ $n -ne 3 ]")

    assert {:ok, %{approved: ~w(a b c), refused: [], commit: sha}} = approve(root, ~w(a b c))

    assert out(root, ~w(rev-list --count HEAD)) == "3\n"
    assert out(root, ~w(rev-parse HEAD)) == sha <> "\n"

    for id <- ~w(a b c) do
      assert "openspec/changes/#{id}/proposed/contract.yaml" in files(root, "HEAD~1")
      refute "openspec/changes/#{id}/contract.yaml" in files(root, "HEAD~1")
      assert "openspec/changes/#{id}/contract.yaml" in files(root, "HEAD")
    end

    refute out(root, ~w(log -1 --format=%B HEAD~1)) =~ "Approved-By"
    assert out(root, ~w(log -1 --format=%B HEAD)) =~ "Approved-By: person"
    assert File.read!(runs) == "run\n"
    assert out(root, ~w(status --porcelain)) == ""
  end

  @tag scenario: "verification/FR-9172/S2"
  test "--check names the refusal of a gate that is red for both together", ctx do
    %{root: root, runs: runs} = ctx
    propose(root, "a", 1)
    propose(root, "b", 2)
    commit(root, "proposals")
    hook(root, runs, "[ $n -gt 1 ]")

    for id <- ~w(a b) do
      assert {output, 0} = check(root, [id])
      assert output =~ "would approve #{id}"
    end

    assert {output, status} = check(root, ~w(a b))
    assert status != 0
    assert output =~ "the gate counts 2 contracts"
    refute output =~ "would approve"
  end

  @tag scenario: "verification/FR-9172/S3"
  test "--check leaves the files, the index and the refs, green or red", ctx do
    %{root: root, runs: runs} = ctx
    propose(root, "a", 1)
    put(root, "notes.md", "staged\n")
    git(root, ~w(add notes.md))
    before = state(root)

    for {red, approved} <- [{"false", ["a"]}, {"true", []}] do
      hook(root, runs, red)

      assert {:ok, %{approved: ^approved, commit: nil}} =
               Approve.approve(root, ["a"], check: true)

      assert state(root) == before
    end

    assert File.read!(runs) == "run\nrun\n"
  end

  @tag scenario: "verification/FR-9172/S4"
  test "a refused commit leaves both as they were, and the next run approves both", ctx do
    %{root: root, runs: runs} = ctx
    propose(root, "a", 1)
    propose(root, "b", 2)
    put(root, "notes.md", "staged\n")
    git(root, ~w(add notes.md))
    before = state(root)
    hook(root, runs, "true")

    assert {:ok, %{approved: [], commit: nil, refused: [{"a", why}, {"b", _}], fixes: fixes}} =
             approve(root, ~w(a b))

    assert why =~ "the gate counts 2 contracts"
    assert fixes == ["approve.commit_refused", "approve.commit_refused"]
    assert state(root) == before

    for id <- ~w(a b) do
      dir = Path.join(root, "openspec/changes/#{id}")
      assert File.read!(Path.join(dir, ".openspec.yaml")) == "status: draft\n"
      assert File.regular?(Path.join(dir, "proposed/contract.yaml"))
      refute File.exists?(Path.join(dir, "contract.yaml"))
    end

    hook(root, runs, "false")
    assert {:ok, %{approved: ~w(a b), refused: []}} = approve(root, ~w(a b))
    assert out(root, ~w(status --porcelain)) == "A  notes.md\n"
  end
end
