defmodule Gatehouse.OpenSpec.DesignBytesTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.DesignBytes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "verification/FR-994/S1"
  test "a design over the limit ends the step warned, naming the file and both sizes",
       %{tmp_dir: root} do
    config(root, design_bytes: 60_000)
    change(root, "add-a-thing", %{"design.md" => String.duplicate("d", 120_000)})
    change(root, "add-a-small-thing", %{"design.md" => "small"})

    refute Gatehouse.Check.blocking?(DesignBytes)

    assert messages(DesignBytes.findings(root)) == [
             "openspec/changes/add-a-thing/design.md: design bytes: 120000 bytes, over the design_bytes: limit of 60000"
           ]

    assert {:ok, text} = Gatehouse.Gates.run_check(DesignBytes, root)
    assert text =~ "add-a-thing/design.md"
  end

  @tag scenario: "verification/FR-994/S2"
  test "an archived design is not measured", %{tmp_dir: root} do
    config(root, design_bytes: 60_000)
    change(root, "archive/2026-10-01-old-thing", %{"design.md" => String.duplicate("d", 120_000)})

    assert DesignBytes.findings(root) == []
  end

  test "without design_bytes nothing is reported", %{tmp_dir: root} do
    config(root, [])
    change(root, "add-a-thing", %{"design.md" => String.duplicate("d", 120_000)})

    assert DesignBytes.findings(root) == []
  end
end
