defmodule Gatehouse.OpenSpec.CoverageMapTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.ScenarioLinks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The fixture product and platform hold ids the platform's own specs
  # hold, so citing them adds no unheld citation (`testing/FR-298`).

  @product_spec """
  ## Requirements

  ### Requirement: `testing/FR-929` - an order is placed

  #### Scenario: a signed-in buyer places an order {#testing/FR-929/S1}
  - **WHEN** a signed-in buyer places an order
  - **THEN** it is kept
  """

  @upstream_spec """
  ## Requirements

  ### Requirement: `testing/FR-059` - a person signs in

  #### Scenario: a known person signs in {#testing/FR-059/S1}
  - **WHEN** a known person signs in
  - **THEN** a session starts
  """

  setup %{tmp_dir: root} do
    upstream = Path.join(root, "upstream")
    config(upstream, trees: ["packages"], source_dirs: ["lib"])
    put(upstream, "openspec/specs/accounts/spec.md", @upstream_spec)
    put(upstream, "packages/k/test/.keep", "")

    put(root, "openspec/specs/orders/spec.md", @product_spec)
    put(root, "apps/a/lib/orders.ex", "defmodule A.Orders do\n  def place, do: :ok\nend\n")
    put(root, "apps/a/test/.keep", "")
    %{root: root, upstream: upstream}
  end

  defp settings(root, extra) do
    config(
      root,
      [trees: ["apps"], source_dirs: ["lib"], upstream: ["upstream"]] ++ extra
    )
  end

  defp of(root, rule),
    do: Enum.filter(ScenarioLinks.findings(root), &(&1.rule == rule))

  defp unlinked?(root, id),
    do: Enum.any?(of(root, "unlinked"), &(&1.message =~ id))

  describe "a coverage row links a product scenario to a platform id" do
    @tag scenario: "verification/FR-1006/S1"
    test "a row naming a held platform scenario links the product scenario", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-059/S1\n")

      refute unlinked?(root, "testing/FR-929/S1")
      assert of(root, "coverage") == []
    end

    @tag scenario: "verification/FR-1006/S1"
    test "with no coverage setting the product scenario stays unlinked", %{root: root} do
      settings(root, [])
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-059/S1\n")

      assert unlinked?(root, "testing/FR-929/S1")
    end

    @tag scenario: "verification/FR-1006/S2"
    test "a row naming a held platform requirement links the product scenario", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")

      put(
        root,
        "openspec/coverage.tsv",
        "# product\tplatform\ntesting/FR-929/S1\ttesting/FR-059\n"
      )

      refute unlinked?(root, "testing/FR-929/S1")
      assert of(root, "coverage") == []
    end

    @tag scenario: "verification/FR-1006/S1"
    test "a malformed row is a finding naming its line", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")

      put(
        root,
        "openspec/coverage.tsv",
        "testing/FR-929/S1\ttesting/FR-059/S1\ntesting/FR-929/S1 testing/FR-059/S1\n"
      )

      assert [%{file: "openspec/coverage.tsv", line: 2, message: message}] =
               of(root, "coverage")

      assert message =~ "two tab-separated columns"
    end

    @tag scenario: "verification/FR-1006/S1"
    test "a mapped scenario that also holds a baseline row asks for its removal", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv", unlinked: "unlinked.baseline")
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-059/S1\n")
      put(root, "unlinked.baseline", "testing/FR-929/S1\n")

      assert [%{message: message}] = of(root, "baselined_linked")
      assert message =~ "testing/FR-929/S1"
    end

    @tag scenario: "verification/FR-1006/S1"
    test "a change to the map reruns the check for a diff", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-059/S5\n")

      assert [_ | _] = ScenarioLinks.for_diff(root, ["openspec/coverage.tsv"])
    end
  end

  describe "a coverage row that no longer holds fails" do
    @tag scenario: "verification/FR-1007/S1"
    test "a platform id the upstream no longer holds fails and unlinks", %{
      root: root,
      upstream: upstream
    } do
      settings(root, coverage: "openspec/coverage.tsv")
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-059/S1\n")

      put(upstream, "openspec/specs/accounts/spec.md", """
      ## Requirements

      ### Requirement: `testing/FR-303` - a person signs in by a link
      """)

      assert [%{file: "openspec/coverage.tsv", line: 1, message: message} = finding] =
               of(root, "coverage")

      assert message =~ "testing/FR-059/S1"
      assert message =~ "testing/FR-929/S1"
      assert Gatehouse.Check.blocking?(ScenarioLinks) and finding.advisory != true
      assert unlinked?(root, "testing/FR-929/S1")

      put(upstream, "openspec/specs/accounts/spec.md", @upstream_spec)
      assert of(root, "coverage") == []
      refute unlinked?(root, "testing/FR-929/S1")
    end

    @tag scenario: "verification/FR-1007/S1"
    test "a platform id only the product itself holds does not link", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")
      put(root, "openspec/coverage.tsv", "testing/FR-929/S1\ttesting/FR-929\n")

      assert [%{message: message}] = of(root, "coverage")
      assert message =~ "testing/FR-929"
      assert unlinked?(root, "testing/FR-929/S1")
    end

    @tag scenario: "verification/FR-1007/S3"
    test "a row whose product scenario no living spec holds is stale", %{root: root} do
      settings(root, coverage: "openspec/coverage.tsv")

      put(
        root,
        "openspec/coverage.tsv",
        "testing/FR-929/S1\ttesting/FR-059/S1\ntesting/FR-930/S1\ttesting/FR-059/S1\n"
      )

      assert [%{file: "openspec/coverage.tsv", line: 2, message: message}] =
               of(root, "coverage")

      assert message =~ "testing/FR-930/S1"
      assert message =~ "stale"
    end
  end
end
