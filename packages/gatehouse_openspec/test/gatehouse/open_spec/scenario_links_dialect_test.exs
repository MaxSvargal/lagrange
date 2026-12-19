defmodule Gatehouse.OpenSpec.ScenarioLinksDialectTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.ScenarioLinks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    put(root, "openspec/specs/fixture-orders/spec.md", """
    ## Requirements

    ### Requirement: fixture-orders/FR-001 An order is placed

    #### Scenario: a placed order {#fixture-orders/FR-001/S1}
    - **WHEN** an order is placed
    - **THEN** it is held

    ### Requirement: fixture-orders/FR-002 An order is priced
    """)

    put(root, "test/order_test.exs", """
    defmodule OrderTest do
      use ExUnit.Case, async: true

      @tag subject: "fixture-orders/FR-002"
      test "a price", do: :ok
    end
    """)

    %{root: root}
  end

  defp of(root, rule),
    do: Enum.filter(ScenarioLinks.findings(root), &(&1.rule == rule))

  @tag scenario: "verification/FR-999/S1"
  test "a test keyed by a bare-id requirement is no orphan", %{root: root} do
    config(root, trees: ["."])

    assert of(root, "orphan_key") == []
    assert MapSet.member?(ScenarioLinks.requirements(root), "fixture-orders/FR-002")
  end

  defp criterion_test(root) do
    put(root, "test/placed_test.exs", """
    defmodule PlacedTest do
      use ExUnit.Case, async: true

      @tag criterion: "fixture-orders/FR-001/S1"
      test "a placed order", do: :ok
    end
    """)
  end

  defp unlinked(root), do: Enum.map(of(root, "unlinked"), & &1.message)

  @tag scenario: "verification/FR-999/S3"
  test "a named tag keys a test", %{root: root} do
    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [trees: ["."]],
        tests: [key_tags: [:criterion, :subject]]
      )
    )

    criterion_test(root)

    assert unlinked(root) == []
  end

  @tag scenario: "verification/FR-999/S3"
  test "the scenario tags the results formatter reads key the archive check too", %{root: root} do
    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [trees: ["."]],
        tests: [scenario_tags: [:criterion]]
      )
    )

    criterion_test(root)

    assert unlinked(root) == []
  end

  @tag scenario: "verification/FR-999/S3"
  test "key tags alone name the scenario tags the results formatter reads", %{root: root} do
    settings = Gatehouse.Tests.Settings.build(root, key_tags: [:subject, :criterion])

    assert settings.scenario_tags == [:criterion]
    assert Gatehouse.Tests.Settings.build(root, []).key_tags == [:subject, :scenario]
    assert Gatehouse.Tests.Settings.build(root, []).scenario_tags == [:scenario]
  end

  @tag scenario: "verification/FR-999/S3"
  test "without the setting a criterion tag keys nothing", %{root: root} do
    config(root, trees: ["."])
    criterion_test(root)

    assert unlinked(root) == ["fixture-orders/FR-001/S1 has no test keyed by it"]
  end
end
