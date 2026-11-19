defmodule Gatehouse.OpenSpec.GraphPlacementTest do
  # protects: the graph check reports a product draft's platform part with an intake branch, and a platform draft that names a product (verification/FR-1345)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.GraphCheck

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp req(id, title, body),
    do: """
    ### Requirement: `#{id}` - #{title}

    #{body}

    #### Scenario: it holds {##{id}/S1}
    - **WHEN** it runs
    - **THEN** it holds
    """

  defp placements(root, id) do
    {:ok, report} = GraphCheck.run(root, id)
    Enum.filter(report.findings, &(&1.kind in ["generic", "product"]))
  end

  @tag scenario: "verification/FR-1345/S1"
  test "verification/FR-1345/S1 a product draft that adds a platform task", %{tmp_dir: tmp} do
    platform = Path.join(tmp, "platform")
    root = Path.join(tmp, "shop")

    put(platform, "openspec/specs/fixture-loop/spec.md", "# fixture-loop\n\n## Requirements\n")
    File.mkdir_p!(root)
    git_init(root)
    config(root, upstream: ["../platform"])

    put(
      root,
      "openspec/specs/fixture-stock/spec.md",
      "# fixture-stock\n\n## Requirements\n\n" <>
        req("fixture-stock/FR-001", "a receipt adds stock", "A receipt SHALL add stock.")
    )

    change(root, "p", %{
      "specs/fixture-stock/spec.md" =>
        "## ADDED Requirements\n\n" <>
          req(
            "fixture-stock/FR-002",
            "a new platform task",
            "`mix gatehouse.stock_audit` SHALL list stock documents."
          ) <>
          "\n" <>
          req(
            "fixture-stock/FR-003",
            "a transfer moves stock",
            "A posted transfer SHALL move stock between warehouses; the gatehouse check passes on it."
          )
    })

    commit(root, "Draft p")

    assert [finding] = placements(root, "p")
    assert finding.kind == "generic"
    assert finding.blocking
    assert finding.ids == ["fixture-stock/FR-002"]
    assert finding.message =~ "intake/shop/p"
  end

  test "a product draft editing a capability only the platform owns is generic", %{tmp_dir: tmp} do
    platform = Path.join(tmp, "platform")
    root = Path.join(tmp, "shop")

    put(platform, "openspec/specs/fixture-loop/spec.md", "# fixture-loop\n\n## Requirements\n")
    File.mkdir_p!(root)
    git_init(root)
    config(root, upstream: ["../platform"])

    change(root, "q", %{
      "specs/fixture-loop/spec.md" =>
        "## ADDED Requirements\n\n" <>
          req("fixture-loop/FR-990", "a task ends", "A task SHALL end in an outcome.")
    })

    commit(root, "Draft q")

    assert [%{kind: "generic", ids: ["fixture-loop/FR-990"]} = finding] = placements(root, "q")
    assert finding.message =~ "fixture-loop"
  end

  @tag scenario: "verification/FR-1345/S2"
  test "verification/FR-1345/S2 a platform draft that names a product", %{tmp_dir: tmp} do
    root = Path.join(tmp, "platform")
    File.mkdir_p!(root)
    git_init(root)
    config(root, placement: [products: ["shop"]])

    change(root, "r", %{
      "specs/fixture-loop/spec.md" =>
        "## ADDED Requirements\n\n" <>
          req("fixture-loop/FR-991", "a loop for Shop", "The loop SHALL post Shop's receipts.") <>
          "\n" <>
          req(
            "fixture-loop/FR-992",
            "a loop ends",
            "The loop SHALL end in an outcome; shopping is a word."
          )
    })

    commit(root, "Draft r")

    assert [finding] = placements(root, "r")
    assert finding.kind == "product"
    assert finding.blocking
    assert finding.ids == ["fixture-loop/FR-991"]
    assert finding.message =~ "shop"
  end

  test "products default to the basenames of consumer_roots", %{tmp_dir: tmp} do
    root = Path.join(tmp, "platform")
    File.mkdir_p!(root)
    git_init(root)
    config(root, consumer_roots: ["../shop"])

    change(root, "r", %{
      "specs/fixture-loop/spec.md" =>
        "## ADDED Requirements\n\n" <>
          req("fixture-loop/FR-993", "a loop for shop", "The loop SHALL serve shop.")
    })

    commit(root, "Draft r")

    assert [%{kind: "product", ids: ["fixture-loop/FR-993"]}] = placements(root, "r")
  end
end
