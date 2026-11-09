defmodule Gatehouse.OpenSpec.PromotionLedgerTest do
  @moduledoc """
  Promoted out of the archived change keep-a-promotion-ledger-not-copies.

  `testing/FR-080` -- the archived-scenarios step of `mix openspec.check`
  reads `openspec/promoted.tsv` against archived `contract.yaml` files, and
  refuses any file left under an archived `contract/`.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.ArchivedScenarios

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "2026-01-01-old"
  @header "# change\ttest\tlive\n"

  setup %{tmp_dir: root} do
    write(root, "openspec/changes/archive/#{@change}/contract.yaml", """
    version: 1
    resources: []
    scenarios:
      - id: fixture-testing/FR-900/S1
        test: contract/a_test.exs
        app: axonn
    """)

    write(root, "apps/axonn/test/live_test.exs", "")
    %{root: root}
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp ledger(root, rows),
    do:
      write(
        root,
        "openspec/promoted.tsv",
        @header <> Enum.map_join(rows, &(Enum.join(&1, "\t") <> "\n"))
      )

  defp failure(root) do
    findings = ArchivedScenarios.findings(root)
    assert findings != []
    Enum.map_join(findings, "\n", &Gatehouse.Finding.describe/1)
  end

  @tag scenario: "testing/FR-080/S1"
  test "a declared test with a resolving row passes", %{root: root} do
    ledger(root, [[@change, "contract/a_test.exs", "apps/axonn/test/live_test.exs"]])

    assert ArchivedScenarios.findings(root) == []
  end

  @tag scenario: "testing/FR-080/S2"
  test "a declared test with no row fails, naming the change and the test", %{root: root} do
    ledger(root, [])

    message = failure(root)
    assert message =~ @change
    assert message =~ "contract/a_test.exs"
  end

  @tag scenario: "testing/FR-080/S2"
  @tag subject: "testing/FR-080/S2/missing-ledger-same-empty-one"
  test "a missing ledger is the same as an empty one", %{root: root} do
    assert failure(root) =~ "contract/a_test.exs"
  end

  @tag scenario: "testing/FR-080/S3"
  test "a row naming a missing live test fails, naming the path", %{root: root} do
    ledger(root, [[@change, "contract/a_test.exs", "apps/axonn/test/gone_test.exs"]])

    assert failure(root) =~ "apps/axonn/test/gone_test.exs"
  end

  @tag scenario: "testing/FR-080/S3"
  @tag subject: "testing/FR-080/S3/live-test-under-upstream-root"
  test "a live test under an upstream root resolves", %{root: root} do
    ledger(root, [[@change, "contract/a_test.exs", "packages/k/test/moved_test.exs"]])
    assert failure(root) =~ "packages/k/test/moved_test.exs"

    write(root, "upstream/packages/k/test/moved_test.exs", "")
    Gatehouse.OpenSpec.TreeFixture.config(root, upstream: ["upstream"])

    assert ArchivedScenarios.findings(root) == []
  end

  @tag scenario: "testing/FR-080/S4"
  test "any file left in an archived contract directory fails, named", %{root: root} do
    ledger(root, [[@change, "contract/a_test.exs", "apps/axonn/test/live_test.exs"]])
    write(root, "openspec/changes/archive/#{@change}/contract/support/world.exs", "")

    assert failure(root) =~ "openspec/changes/archive/#{@change}/contract/support/world.exs"
  end

  @tag scenario: "testing/FR-080/S5"
  test "a row for an archived change that does not exist fails, named", %{root: root} do
    ledger(root, [
      [@change, "contract/a_test.exs", "apps/axonn/test/live_test.exs"],
      ["2026-01-02-never", "contract/b_test.exs", "apps/axonn/test/live_test.exs"]
    ])

    assert failure(root) =~ "2026-01-02-never"
  end

  @tag scenario: "testing/FR-080/S6"
  test "two rows with one key fail, naming the key", %{root: root} do
    ledger(root, [
      [@change, "contract/a_test.exs", "apps/axonn/test/live_test.exs"],
      [@change, "contract/a_test.exs", "apps/axonn/test/live_test.exs"]
    ])

    message = failure(root)
    assert message =~ "#{@change} contract/a_test.exs has more than one row"
  end
end
