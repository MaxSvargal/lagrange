defmodule Gatehouse.OpenSpec.BackedEdgesTest do
  # protects: each depends_on edge is backed by what the change cites, and --fix drops only the unbacked ones (verification/FR-1294)
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the status task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @delta """
  ## ADDED Requirements

  ### Requirement: `fixture-cap/FR-10` - a rule

  The system SHALL hold.

  #### Scenario: it holds {#fixture-cap/FR-10/S1}
  - **WHEN** read
  - **THEN** it holds
  """

  @b_yaml "schema: lagrange\nstatus: approved\ndepends_on: [ledger]\nstream: loop\nblast_radius: contained\n"

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)

    config(root, [])

    put(root, "openspec/changes/ledger/.openspec.yaml", "status: approved\n")
    put(root, "openspec/changes/ledger/specs/cap/spec.md", @delta)
    put(root, "openspec/changes/ledger/tasks.md", "- [ ] 1.1 Build `fixture-cap/FR-10`\n")

    put(root, "openspec/changes/posts/.openspec.yaml", @b_yaml)
    put(root, "openspec/changes/posts/proposal.md", @proposal)
    put(root, "openspec/changes/posts/tasks.md", "- [ ] 1.1 Something else\n")
    %{root: root}
  end

  defp status_task(argv),
    do: capture_io(fn -> Mix.Task.rerun("gatehouse.openspec.status", argv) end)

  defp yaml(root, id), do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))

  defp unbacked(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    for f <- Status.tree_findings(Tree.load(root, settings), settings),
        f.rule == "unbacked dependency",
        do: f
  end

  @tag scenario: "verification/FR-1294/S1"
  test "verification/FR-1294/S1 an unbacked edge warns, and --fix drops it and nothing else",
       %{root: root} do
    assert [%{advisory: true, message: message}] = unbacked(root)
    assert message =~ "posts depends on ledger"
    assert message =~ "cites nothing of ledger"
    assert message =~ "fixture-cap/FR-10"

    out = status_task([])
    assert out =~ "posts depends on ledger"

    out = status_task(["--fix"])
    assert out =~ "dropped posts -> ledger"

    assert yaml(root, "posts") ==
             "schema: lagrange\nstatus: approved\ndepends_on: []\nstream: loop\nblast_radius: contained\n"

    assert unbacked(root) == []
  end

  @tag scenario: "verification/FR-1294/S2"
  test "verification/FR-1294/S2 an edge the proposal names stays", %{root: root} do
    put(
      root,
      "openspec/changes/posts/proposal.md",
      @proposal <> "\nposts comes after ledger: it reads ledger's output.\n"
    )

    assert unbacked(root) == []
    refute status_task(["--fix"]) =~ "posts -> ledger"
    assert yaml(root, "posts") == @b_yaml
  end

  @tag scenario: "verification/FR-1294/S2"
  test "verification/FR-1294/S2 an edge to an archived change and a cited edge stay", %{
    root: root
  } do
    put(root, "openspec/changes/posts/tasks.md", "- [ ] 1.1 Read `fixture-cap/FR-10`\n")
    put(root, "openspec/changes/C/.openspec.yaml", "status: approved\ndepends_on: [old]\n")
    put(root, "openspec/changes/archive/2026-01-01-old/proposal.md", @proposal)

    assert unbacked(root) == []
    status_task(["--fix"])
    assert yaml(root, "posts") == @b_yaml
    assert yaml(root, "C") == "status: approved\ndepends_on: [old]\n"
  end

  @tag scenario: "verification/FR-1294/S3"
  test "verification/FR-1294/S3 an edge backed by a module the dependency adds stays across two runs",
       %{root: root} do
    config(root, sources: ["lib"])

    put(
      root,
      "openspec/changes/ledger/contract.yaml",
      "status: draft\nresources:\n  - module: App.Ledger\n    app: app\nscenarios: []\n"
    )

    put(root, "openspec/changes/posts/tasks.md", "- [ ] 1.1 Post through `App.Ledger`\n")

    for _ <- 1..2 do
      refute status_task(["--fix"]) =~ "posts -> ledger"
      assert yaml(root, "posts") == @b_yaml
      assert unbacked(root) == []
    end
  end

  @tag scenario: "verification/FR-1294/S4"
  test "verification/FR-1294/S4 approval prints the unbacked edge and approves", %{root: root} do
    put(root, "openspec/changes/posts/.openspec.yaml", "status: draft\ndepends_on: [ledger]\n")

    put(root, "openspec/changes/posts/specs/verification/spec.md", """
    ## ADDED Requirements

    ### Requirement: `verification/FR-1008` a thing

    The system SHALL do a thing.

    #### Scenario: it does {#verification/FR-1008/S1}
    - **WHEN** asked
    - **THEN** it does
    """)

    config(root, validate: ["true"])
    git_init(root)
    commit(root, "fixture")

    out = capture_io(fn -> Mix.Task.rerun("gatehouse.openspec.approve", ["posts", "--check"]) end)
    assert out =~ "would approve posts"
    assert out =~ ~r/unbacked: posts depends on ledger.*cites nothing of ledger/

    assert {:ok, %{approved: ["posts"], unbacked: [line]}} =
             Approve.approve(root, ["posts"], actor: :person)

    assert line =~ "posts depends on ledger"
    assert line =~ "cites nothing of ledger"
    assert yaml(root, "posts") =~ "status: approved"
  end
end
