defmodule Gatehouse.Bookkeeping.HandLinesTest do
  @moduledoc "`testing/FR-1263/S3`, `verification/FR-1234/S4`: derived bookkeeping rows rise only with a change."
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping
  alias Gatehouse.Bookkeeping.Raises
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp lane!(dir, files) do
    GitFixture.repo!(dir, Map.put(files, ".gatehouse.exs", "[]\n"))
    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
  end

  @tag subject: "testing/FR-1263/default-kinds-read-the-derived-files"
  test "a project that names no kinds reads the derived files with the defaults" do
    settings = Bookkeeping.build([])

    assert Bookkeeping.kind("apps/shop/hand_lines.ceiling", settings) == :keyed
    assert Bookkeeping.kind("apps/shop/test/access.matrix", settings) == :lock
    assert Bookkeeping.kind("apps/shop/test/derived.lock", settings) == :register
    assert Bookkeeping.ratchet("apps/shop/hand_lines.ceiling", settings) == [ratchet: :down]
    assert Bookkeeping.ratchet("apps/shop/test/access.matrix", settings) == [ratchet: :down]
  end

  @tag scenario: "testing/FR-1263/S3"
  test "a raised hand-lines row with no change fails naming the row", %{tmp_dir: dir} do
    lane!(dir, %{"hand_lines.ceiling" => "Shop.Note 120\nShop.Order 40\n"})
    GitFixture.put!(dir, "hand_lines.ceiling", "Shop.Note 150\nShop.Order 40\n")

    assert [finding] = Raises.findings(dir)
    assert finding.file == "hand_lines.ceiling"
    assert finding.message =~ "`Shop.Note` rose from 120 to 150"

    GitFixture.put!(
      dir,
      "hand_lines.ceiling",
      "Shop.Note 150  # change: more-notes\nShop.Order 40\n"
    )

    assert Raises.findings(dir) == []
  end

  @tag subject: "verification/FR-1234/a-loosened-matrix-row-is-a-raise"
  test "an access matrix row that turns from refuse to allow is a raise", %{tmp_dir: dir} do
    lane!(dir, %{"test/access.matrix" => "Shop.Note.update\tviewer\tactive\trefuse\n"})
    GitFixture.put!(dir, "test/access.matrix", "Shop.Note.update\tviewer\tactive\tallow\n")

    assert [finding] = Raises.findings(dir)
    assert finding.message =~ "rose from refuse to allow"

    GitFixture.put!(dir, "test/access.matrix", "Shop.Note.update\tviewer\tactive\trefuse\n")
    assert Raises.findings(dir) == []
  end
end
