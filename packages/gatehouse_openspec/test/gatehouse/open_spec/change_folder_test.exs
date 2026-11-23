defmodule Gatehouse.OpenSpec.ChangeFolderTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ChangeFolder

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @since ~D[2026-11-22]

  defp change!(root, id, created, files) do
    change(root, id, files)
    put(root, "openspec/changes/#{id}/.openspec.yaml", "schema: lagrange\ncreated: #{created}\n")
  end

  defp lagrange_files do
    %{
      "proposal.md" => "x",
      "tasks.md" => "x",
      "specs/sales/spec.md" => "x",
      "evidence/sort.tsv" => "x",
      "contract/orders_test.exs" => "x",
      "person/run.md" => "x"
    }
  end

  @tag scenario: "coding-loop/FR-708/S1"
  test "a new change with a loose file is refused, naming it and evidence/", %{tmp_dir: root} do
    change!(root, "add-a-thing", "2026-11-23", Map.put(lagrange_files(), "residue/notes.md", "x"))

    assert [finding] = ChangeFolder.findings(root, since: @since)
    assert finding.blocking
    assert finding.message =~ "residue/notes.md"
    assert finding.message =~ "evidence/"
    assert Gatehouse.Finding.blocks?(finding, true)

    File.rm_rf!(Path.join(root, "openspec/changes/add-a-thing/residue"))
    assert ChangeFolder.findings(root, since: @since) == []
  end

  @tag scenario: "coding-loop/FR-708/S2"
  test "an older change is listed, not failed", %{tmp_dir: root} do
    change!(root, "old-thing", "2026-11-01", Map.put(lagrange_files(), "sort.tsv", "x"))
    put(root, "openspec/changes/archive/2026-01-01-gone/loose.txt", "x")

    assert [finding] = ChangeFolder.findings(root, since: @since)
    assert finding.advisory
    assert finding.message =~ "sort.tsv"
    assert finding.file == "openspec/changes/old-thing/sort.tsv"
    refute Gatehouse.Finding.blocks?(finding, true)
  end
end
