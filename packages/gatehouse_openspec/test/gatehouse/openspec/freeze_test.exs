defmodule Gatehouse.OpenSpec.FreezeTest do
  # protects: a frozen capability does not grow without a removal or a reason (testing/FR-931)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Freeze

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @added """
  ## ADDED Requirements

  ### Requirement: `testing/FR-931` — a new rule

  The tool SHALL do a thing.
  """

  setup %{tmp_dir: root} do
    config(root, freeze: ["testing"])
    put(root, "openspec/specs/testing/spec.md", "# testing\n")
    :ok
  end

  @tag scenario: "testing/FR-931/S1"
  test "a change adding to a frozen capability and removing none fails naming the requirement",
       %{tmp_dir: root} do
    change(root, "grow", %{"specs/testing/spec.md" => @added})

    assert [finding] = Freeze.findings(root)
    assert Gatehouse.Finding.blocks?(finding, Gatehouse.Check.blocking?(Freeze))
    assert finding.message =~ "`testing/FR-931` — a new rule adds to frozen testing"
  end

  @tag scenario: "testing/FR-931/S2"
  test "a stated reason passes and prints the reason", %{tmp_dir: root} do
    change(root, "grow", %{
      "specs/testing/spec.md" => "Freeze reason: the gate needs one more rule\n\n" <> @added
    })

    assert [finding] = Freeze.findings(root)
    refute Gatehouse.Finding.blocks?(finding, Gatehouse.Check.blocking?(Freeze))
    assert finding.message =~ "the gate needs one more rule"
  end

  @tag subject: "testing/FR-931/S1/removal-pays-and-other-capabilities-are-free"
  test "removing as many, or growing an unfrozen capability, finds nothing", %{tmp_dir: root} do
    removed = "\n## REMOVED Requirements\n\n### Requirement: `testing/FR-001` — old\n"
    change(root, "swap", %{"specs/testing/spec.md" => @added <> removed})
    change(root, "other", %{"specs/billing/spec.md" => @added})

    assert Freeze.findings(root) == []
    config(root, [])
    change(root, "grow", %{"specs/testing/spec.md" => @added})
    assert Freeze.findings(root) == []
  end
end
