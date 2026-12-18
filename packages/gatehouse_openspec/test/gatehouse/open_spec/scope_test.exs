defmodule Gatehouse.OpenSpec.ScopeTest do
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{ArchivedScenarios, ChangeShape, ScenarioLinks, Scope}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @archived "openspec/changes/archive/2026-01-01-old/contract.yaml"

  setup %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["."])
    put(root, "README.md", "fixture\n")
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    commit(root, "Start")
    %{root: root}
  end

  defp stray(root, id), do: put(root, "openspec/changes/#{id}/screenshots/a.png", "")

  defp blocking(judged, check),
    do: for({^check, fs} <- judged, f <- fs, f.blocking, do: f.file || f.message)

  defp lane(root), do: git(root, ~w(checkout -q -b lane))

  @tag scenario: "verification/FR-9200/S1"
  test "an archived change's finding counts only when the diff touches it", %{root: root} do
    put(
      root,
      @archived,
      "scenarios:\n  - id: fixture-shop/FR-001/S1\n    test: contract/a_test.exs\n"
    )

    commit(root, "Archive")
    lane(root)

    assert [_finding] = ArchivedScenarios.findings(root)
    assert blocking(Scope.judge(root, :all), ArchivedScenarios) == []
    assert blocking(Scope.judge(root, {:diff, "main"}), ArchivedScenarios) == []

    put(root, @archived, File.read!(Path.join(root, @archived)) <> "# moved\n")

    assert blocking(Scope.judge(root, {:diff, "main"}), ArchivedScenarios) == [@archived]
  end

  @tag scenario: "verification/FR-9200/S2"
  test "the diff scope blocks on what it touches and counts the rest", %{root: root} do
    stray(root, "leftover")
    commit(root, "Old stray")
    lane(root)
    stray(root, "fresh")

    judged = Scope.judge(root, {:diff, "main"})

    assert blocking(judged, ChangeShape) == ["openspec/changes/fresh/"]
    assert [note] = for({ChangeShape, fs} <- judged, f <- fs, f.rule == "scope", do: f)
    assert note.message =~ "1 findings outside the diff against main"
  end

  @tag scenario: "verification/FR-9200/S3"
  test "the full sweep fails on a rise over the baseline and rewrites it on a fall", %{root: root} do
    stray(root, "leftover")
    Scope.write(root, Scope.counts(Scope.live(root, [])))

    assert Scope.read(root)[ChangeShape] == 1
    assert blocking(Scope.judge(root, :all), ChangeShape) == []

    stray(root, "fresh")
    assert "openspec/check.baseline" in blocking(Scope.judge(root, :all), ChangeShape)

    File.rm_rf!(Path.join(root, "openspec/changes/fresh"))
    File.rm_rf!(Path.join(root, "openspec/changes/leftover"))
    File.cd!(root, fn -> Mix.Tasks.Gatehouse.Openspec.Check.run(["--all"]) end)

    assert Scope.read(root)[ChangeShape] == 0
  end

  @tag scenario: "verification/FR-9200/S4"
  test "a check with no baseline row fails the full sweep", %{root: root} do
    Scope.write(root, Map.delete(Scope.counts(Scope.live(root, [])), ChangeShape))

    assert [message] = blocking(Scope.judge(root, :all), ChangeShape)
    assert message == "openspec/check.baseline"

    assert_raise Mix.Error, ~r/ChangeShape failed/, fn ->
      File.cd!(root, fn -> Mix.Tasks.Gatehouse.Openspec.Check.run(["--all"]) end)
    end
  end

  @spec_md "openspec/specs/fixture-orders/spec.md"

  @tag scenario: "verification/FR-9200/S5"
  test "an unlinked scenario blocks in the diff only when the diff adds it", %{root: root} do
    put(root, @spec_md, """
    ## Requirements

    ### Requirement: fixture-orders/FR-001 An order is placed

    #### Scenario: a placed order {#fixture-orders/FR-001/S1}
    - **WHEN** an order is placed
    - **THEN** it is held
    """)

    commit(root, "Spec")
    lane(root)

    put(
      root,
      @spec_md,
      File.read!(Path.join(root, @spec_md)) <>
        """

        #### Scenario: a priced order {#fixture-orders/FR-001/S2}
        - **WHEN** an order is priced
        - **THEN** it holds a price
        """
    )

    unlinked =
      for {ScenarioLinks, fs} <- Scope.judge(root, {:diff, "main"}),
          f <- fs,
          f.rule == "unlinked",
          do: f

    assert [{"fixture-orders/FR-001/S1", false}, {"fixture-orders/FR-001/S2", true}] =
             for(f <- unlinked, do: {hd(String.split(f.message)), f.blocking})
  end
end
