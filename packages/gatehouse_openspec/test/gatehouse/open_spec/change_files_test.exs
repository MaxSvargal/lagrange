defmodule Gatehouse.OpenSpec.ChangeFilesTest do
  # protects: verification/FR-1070
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ChangeFiles

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp files(root), do: Enum.map(ChangeFiles.findings(root), & &1.file)

  @tag scenario: "verification/FR-1070/S1"
  test "a stray source file is named", %{tmp_dir: root} do
    change(root, "add-a-thing", %{"proposal.md" => "x", "notes.ex" => "x"})

    assert files(root) == ["openspec/changes/add-a-thing/notes.ex"]
    assert {:failed, text} = Gatehouse.Gates.run_check(ChangeFiles, root)
    assert text =~ "notes.ex"
  end

  @tag scenario: "verification/FR-1070/S2"
  test "the files the process reads pass", %{tmp_dir: root} do
    change(root, "add-a-thing", %{
      "proposal.md" => "x",
      "contract.yaml" => "x",
      "contract/orders_test.exs" => "x",
      "evidence/run.log" => "x",
      "proposed/contract.yaml" => "x",
      "scr/scr-001.md" => "x",
      "specs/sales/spec.md" => "x"
    })

    assert files(root) == []
  end

  @tag scenario: "verification/FR-1070/S3"
  test "a product adds an extension", %{tmp_dir: root} do
    change(root, "add-a-thing", %{"rates.csv" => "x"})
    assert files(root) == ["openspec/changes/add-a-thing/rates.csv"]

    config(root, change_files: [extensions: [".csv"]])
    assert files(root) == []
  end

  test "an archived change is not read", %{tmp_dir: root} do
    put(root, "openspec/changes/archive/2026-01-01-old/run.log", "x")
    change(root, "add-a-thing", %{"proposal.md" => "x"})

    assert files(root) == []
  end
end
