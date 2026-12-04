defmodule Gatehouse.OpenSpec.CitedIdsTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{CitedIds, IdNext}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @ceiling "ops/cited.tsv"
  @agents "agents"
  @deployment "deployment"
  @api "api"
  @ghost "ghost"
  @sandbox "sandbox"

  setup %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["lib"], cited: @ceiling)
    put(root, "openspec/changes/.keep", "")

    put(root, "openspec/specs/deployment/spec.md", """
    ### Requirement: `deployment/FR-072` — a host converges

    #### Scenario: it converges {#deployment/FR-072/S1}
    """)

    put(root, "lib/host.ex", """
    # Holds deployment/FR-072 and cites deployment/FR-075, #{@agents}/FR-440.
    # See ../agents/FR-1 and apps/agents/FR-2: paths, not citations.
    """)

    put(root, "openspec/changes/archive/old/tasks.md", "#{@deployment}/FR-120\n")
    put(root, @ceiling, "# rows\nagents\t1\ndeployment\t1\n")
    commit(root, "tree")
    :ok
  end

  test "the unheld citations are counted per namespace outside the OpenSpec root",
       %{tmp_dir: root} do
    assert CitedIds.counts(root) == %{"agents" => 1, "deployment" => 1}
    assert CitedIds.findings(root) == []
    assert CitedIds.Lowered.findings(root) == []
  end

  @tag scenario: "testing/FR-298/S1"
  test "testing/FR-298/S1 a new unheld citation over the ceiling fails naming the file and the id",
       %{tmp_dir: root} do
    assert Gatehouse.Check.blocking?(CitedIds)
    put(root, "lib/agent.ex", "# `#{@agents}/FR-441` runs the agent.\n")

    assert messages(CitedIds.findings(root)) == [
             "lib/agent.ex:1: cited ids: #{@agents}/FR-441 is held by no spec; agents cites 2, over its row of 1 in #{@ceiling}"
           ]
  end

  @tag subject: "Gatehouse.OpenSpec.CitedIds.Lowered.findings/1/under-row-reports-lower-row"
  test "a namespace under its row is reported with the row to lower it to", %{tmp_dir: root} do
    refute Gatehouse.Check.blocking?(CitedIds.Lowered)
    put(root, "lib/host.ex", "# Holds deployment/FR-072.\n")
    commit(root, "drop the citations")

    assert messages(CitedIds.Lowered.findings(root)) == [
             "#{@ceiling}: cited ids: agents cites 0 ids no spec holds, under its row of 1; lower it to 0",
             "#{@ceiling}: cited ids: deployment cites 0 ids no spec holds, under its row of 1; lower it to 0"
           ]

    CitedIds.write(root)
    assert CitedIds.read(root, @ceiling) == %{}
  end

  @tag scenario: "testing/FR-298/S3"
  test "testing/FR-298/S3 writing never raises a row or adds one", %{tmp_dir: root} do
    put(root, "lib/host.ex", """
    # #{@agents}/FR-440 #{@agents}/FR-441 #{@api}/FR-1 #{@api}/FR-2 #{@ghost}/FR-1
    """)

    put(root, @ceiling, "# rows\nagents\t5\napi\t1\n")
    commit(root, "rows")
    assert CitedIds.counts(root) == %{"agents" => 2, "api" => 2, "ghost" => 1}

    assert {:ok, kept} = CitedIds.write(root)

    assert CitedIds.read(root, @ceiling) == %{"agents" => 2, "api" => 1}
    assert Enum.sort(kept) == [{"api", 2, 1}, {"ghost", 1, nil}]
  end

  @tag subject: "Gatehouse.OpenSpec.CitedIds.findings/1/no-changed-file-names-every-citation"
  test "with no changed file a namespace over its row names every citation", %{tmp_dir: root} do
    put(root, @ceiling, "# rows\ndeployment\t1\n")
    commit(root, "drop the agents row")

    assert messages(CitedIds.findings(root)) == [
             "lib/host.ex:1: cited ids: #{@agents}/FR-440 is held by no spec; agents cites 1, over its row of 0 in #{@ceiling}"
           ]
  end

  @tag scenario: "verification/FR-1030/S1"
  test "a fixture id in a test is counted in no namespace and passes", %{tmp_dir: root} do
    config(root, trees: ["lib", "packages"], cited: @ceiling)
    put(root, "packages/gatehouse_openspec/test/tree_test.exs", "# builds fixture-x/FR-1\n")

    assert CitedIds.counts(root) == %{"agents" => 1, "deployment" => 1}
    assert CitedIds.findings(root) == []
  end

  @tag scenario: "verification/FR-1030/S2"
  test "a fixture id in library code fails naming the file and the id", %{tmp_dir: root} do
    config(root, trees: ["lib", "packages"], cited: @ceiling)
    put(root, "packages/lagrange_engine/lib/flow.ex", "# cites fixture-x/FR-1\n")

    assert [finding] = CitedIds.findings(root)
    assert finding.blocking

    assert Gatehouse.Finding.describe(finding) ==
             "packages/lagrange_engine/lib/flow.ex:1: cited ids: fixture-x/FR-1 is a fixture id outside a test/ directory"
  end

  @tag subject: "Gatehouse.OpenSpec.CitedIds.cited/1/escape-letter-is-not-a-namespace"
  test "an id after a \\n or \\t escape is read without the escape's letter", %{tmp_dir: root} do
    put(root, "lib/rows.ex", "@rows \"# rows\\n#{@agents}/FR-440\\tdeployment/FR-072\\n\"\n")

    assert CitedIds.counts(root) == %{"agents" => 2, "deployment" => 1}
  end

  @tag scenario: "testing/FR-298/S2"
  test "testing/FR-298/S2 allocation skips a number the source cites", %{tmp_dir: root} do
    assert IdNext.next("deployment", 1, root) == {:ok, ["deployment/FR-076"]}
  end

  describe "an adopted namespace" do
    setup %{tmp_dir: root} do
      put(root, "openspec/changes/adopt/specs/hosting/spec.md", """
      ## ADDED Requirements

      ### Requirement: `#{@sandbox}/FR-001` — a failed step releases what it acquired

      The platform SHALL release it.

      #### Scenario: it releases {##{@sandbox}/FR-001/S1}
      """)

      put(root, "lib/probe.ex", "# Every route answers (`#{@sandbox}/FR-001`).\n")
      commit(root, "adopt sandbox")
      :ok
    end

    @tag scenario: "testing/FR-944/S1"
    test "testing/FR-944/S1 with its requirements in a hosting delta it needs no row",
         %{tmp_dir: root} do
      refute Map.has_key?(CitedIds.read(root, @ceiling), "sandbox")
      refute Map.has_key?(CitedIds.counts(root), "sandbox")
      assert CitedIds.findings(root) == []
    end

    @tag scenario: "testing/FR-944/S2"
    test "testing/FR-944/S2 a citation no spec holds fails at a ceiling of zero",
         %{tmp_dir: root} do
      put(root, "lib/gateway.ex", "\n# Routes (`#{@sandbox}/FR-999`).\n")

      assert messages(CitedIds.findings(root)) == [
               "lib/gateway.ex:2: cited ids: #{@sandbox}/FR-999 is held by no spec; sandbox cites 1, over its row of 0 in #{@ceiling}"
             ]
    end
  end
end
