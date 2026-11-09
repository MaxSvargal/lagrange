defmodule Gatehouse.OpenSpec.ValidityTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Validity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "testing/FR-924/S2"
  test "an absent validator fails the check and names the CLI", %{tmp_dir: root} do
    change(root, "real")
    config(root, validate: ["openspec-not-installed", "validate"])

    assert [finding] = Validity.findings(root)
    assert finding.message =~ "`openspec-not-installed` is not on PATH"
    assert finding.message =~ "npm install -g @fission-ai/openspec"
  end

  test "a validator that exits non-zero having rejected nothing did not validate", %{
    tmp_dir: root
  } do
    assert {:error, reason} = Validity.failed_items(root, ["sh", "-c", "echo broken; exit 3"])
    assert reason =~ "exited 3: broken"
  end

  test "a validator that rejects items exits non-zero and answers with them", %{tmp_dir: root} do
    assert {:ok, ["change/broken"]} =
             Validity.failed_items(root, [
               "sh",
               "-c",
               "printf '  \\342\\234\\227 change/broken\\n'; exit 1"
             ])
  end
end
