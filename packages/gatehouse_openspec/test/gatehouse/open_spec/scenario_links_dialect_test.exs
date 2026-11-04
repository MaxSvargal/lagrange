defmodule Gatehouse.OpenSpec.ScenarioLinksDialectTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.ScenarioLinks

  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    put(root, "openspec/specs/orders/spec.md", """
    ## Requirements

    ### Requirement: orders/FR-001 An order is placed

    #### Scenario: a placed order {#orders/FR-001/S1}
    - **WHEN** an order is placed
    - **THEN** it is held

    ### Requirement: orders/FR-002 An order is priced
    """)

    put(root, "test/order_test.exs", """
    defmodule OrderTest do
      use ExUnit.Case, async: true

      @tag subject: "orders/FR-002"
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
    assert MapSet.member?(ScenarioLinks.requirements(root), "orders/FR-002")
  end
end
