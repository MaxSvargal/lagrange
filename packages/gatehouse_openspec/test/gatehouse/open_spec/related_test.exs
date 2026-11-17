defmodule Gatehouse.OpenSpec.RelatedTest do
  # protects: verification/FR-1306
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Related

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp draft(root, id, why, status \\ "draft") do
    change(root, id, %{"proposal.md" => "## Why\n\n#{why}\n\n## What Changes\n\n- x\n"})
    put(root, "openspec/changes/#{id}/.openspec.yaml", "status: #{status}\n")
  end

  defp rank(root, words, top \\ 10), do: Related.rank(root, words, top)

  @tag scenario: "verification/FR-1306/S1"
  test "a change and a requirement on the topic are listed, an archived one is not", %{
    tmp_dir: root
  } do
    draft(root, "warm-the-slot-pool", "Warm slots are cold on every checkout.")
    draft(root, "other-topic", "Invoices are slow.")

    put(
      root,
      "openspec/changes/archive/2026-10-01-old-warm-slots/proposal.md",
      "## Why\n\nWarm slots.\n"
    )

    put(
      root,
      "openspec/specs/coding-loop/spec.md",
      "### Requirement: `coding-loop/FR-447` - the warm slot pool is sized\n\nThe pool holds slots.\n\n#### Scenario: x {#coding-loop/FR-447/S1}\n- **GIVEN** a\n"
    )

    lines = rank(root, "warm slot pool")

    assert Enum.any?(lines, &(&1 =~ "change (draft) warm-the-slot-pool"))
    assert Enum.any?(lines, &(&1 =~ "requirement coding-loop/FR-447"))
    refute Enum.any?(lines, &(&1 =~ "old-warm-slots" or &1 =~ "other-topic"))
  end

  @tag scenario: "verification/FR-1306/S2"
  test "a rare term outranks a common one", %{tmp_dir: root} do
    for n <- 1..4, do: draft(root, "gate-#{n}", "The gate gate gate runs.")
    draft(root, "isolation", "The gate keeps tenancy apart.")

    assert [first | _] = rank(root, "gate tenancy")
    assert first =~ "isolation"
  end

  @tag scenario: "verification/FR-1306/S3"
  test "at most ten entries", %{tmp_dir: root} do
    for n <- 1..15,
        do: draft(root, "gate-change-#{String.pad_leading("#{n}", 2, "0")}", "Gate #{n}.")

    draft(root, "unrelated", "Invoices.")

    assert length(rank(root, "gate")) == 10
    assert length(rank(root, "gate", 12)) == 12
  end
end
