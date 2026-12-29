defmodule Gatehouse.OpenSpec.ApproveReplayTest do
  # protects: verification/FR-9156, verification/FR-9170 the readonly step passes what an approval wrote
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

  describe "an approval of two changes staged and not committed" do
    setup %{tmp_dir: root} do
      change(root, "d", %{
        "proposal.md" => @proposal,
        "specs/orders/spec.md" => String.replace(@delta, "FR-001", "FR-002"),
        "tasks.md" => @tasks,
        "proposed/contract.yaml" => String.replace(@contract, "FR-001", "FR-002")
      })

      repo!(root)

      assert {:ok, %{approved: ["c", "d"]}} =
               Approve.approve(root, ["c", "d"], actor: :person, person: "Nobody <n@example.com>")

      git(root, ~w(add -A))
      :ok
    end

    defp judged(root, actor) do
      Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_ACTOR" => actor})
      Readonly.run(root, base: "main")
    end

    defp names_both({_outcome, text}) do
      assert text =~ "openspec/changes/c/contract.yaml: added"
      assert text =~ "openspec/changes/d/contract.yaml: added"
    end

    @tag scenario: "verification/FR-9170/S1"
    test "passes for a person", %{tmp_dir: root} do
      assert judged(root, "person") == :ok
    end

    @tag scenario: "verification/FR-9170/S2"
    test "is refused whole over one more line or one more file", %{tmp_dir: root} do
      contract = "openspec/changes/d/contract.yaml"
      approved = File.read!(Path.join(root, contract))

      put(root, contract, approved <> "\n")
      git(root, ~w(add -A))
      names_both(judged(root, "person"))

      put(root, contract, approved)
      put(root, "lib/a.ex", "defmodule A do\nend\n")
      git(root, ~w(add -A))
      names_both(judged(root, "person"))
    end

    @tag scenario: "verification/FR-9170/S2"
    test "is refused when a written path is left out or edited after the staging", %{
      tmp_dir: root
    } do
      git(root, ~w(reset -q -- openspec/changes/d/.openspec.yaml))
      names_both(judged(root, "person"))

      git(root, ~w(add -A))
      put(root, "openspec/changes/d/contract.yaml", "scenarios: []\n")
      assert {:warned, text} = judged(root, "person")
      assert text =~ "openspec/changes/d/contract.yaml: added"
    end

    @tag scenario: "verification/FR-9170/S2"
    test "leaves the index as it was, so git still sees each later edit", %{tmp_dir: root} do
      put(root, "openspec/changes/d/tasks.md", @tasks <> "\n")
      git(root, ~w(add -A))
      index = Path.join(root, ".git/index")
      before = File.read!(index)
      names_both(judged(root, "person"))
      assert File.read!(index) == before
    end

    @tag scenario: "verification/FR-9170/S3"
    test "stays refused for an agent and a runner", %{tmp_dir: root} do
      for actor <- ~w(agent runner), do: names_both(judged(root, actor))
    end
  end
end
