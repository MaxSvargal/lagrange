defmodule Ops.DocLinksWholeTreeTest do
  # protects: verification/FR-1083, a clean tree passes the doc_links step whole
  # and prepush lists it, so a push reads every doc.
  use ExUnit.Case, async: true

  @tag scenario: "verification/FR-1083/S3"
  test "every agent-read doc of this repository resolves, and prepush lists the step" do
    assert Gatehouse.DocLinks.findings(Ops.Gates.root(), globs: Ops.DocLinks.globs()) == []

    assert Enum.any?(Ops.Gates.list(:prepush), &(&1.name == "doc_links"))
    assert Enum.any?(Ops.Gates.list(:precommit), &(&1.name == "doc_links"))
  end
end
