# protects: testing/FR-1263/S3 - a raised hand_lines.ceiling row needs a change
defmodule Gatehouse.Bookkeeping.HandLinesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping
  alias Gatehouse.Bookkeeping.{Debt, Raises}
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ceiling "apps/shop/hand_lines.ceiling"

  defp lane!(dir, files) do
    GitFixture.repo!(dir, Map.put(files, @ceiling, "# Hand-written test lines.\nNote 120\n"))
    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
  end

  test "hand_lines.ceiling is a keyed ceiling that only falls by default" do
    settings = Bookkeeping.build([])

    assert Bookkeeping.kind(@ceiling, settings) == :keyed
    assert Bookkeeping.ratchet(@ceiling, settings)[:ratchet] == :down
    refute settings.ratchet_table
  end

  @tag scenario: "testing/FR-1263/S3"
  test "a raised row with no change tail fails naming the row", %{tmp_dir: dir} do
    lane!(dir, %{})
    GitFixture.put!(dir, @ceiling, "# Hand-written test lines.\nNote 150\n")

    assert [finding] = Raises.findings(dir)
    assert finding.blocking
    assert finding.file == @ceiling
    assert finding.line == 2
    assert finding.message =~ "`Note` rose from 120 to 150"
    assert Debt.findings(dir) == []
  end

  @tag scenario: "testing/FR-1263/S3"
  test "a raised row with a change tail, or a lowered one, is no finding", %{tmp_dir: dir} do
    lane!(dir, %{})
    GitFixture.put!(dir, @ceiling, "Note 150  # change: grow-the-notes\nTask 10\n")
    assert Raises.findings(dir) == []

    GitFixture.put!(dir, @ceiling, "Note 80\n")
    assert Raises.findings(dir) == []
  end

  test "a project's own ratchets table keeps the hand_lines entry", %{tmp_dir: dir} do
    config = """
    [bookkeeping: [ratchets: [{"docs/bytes.ceiling", owner: "@ana", ratchet: :down}]]]
    """

    lane!(dir, %{".gatehouse.exs" => config, "docs/bytes.ceiling" => "1\n"})
    GitFixture.put!(dir, @ceiling, "Note 121\n")

    assert [finding] = Raises.findings(dir)
    assert finding.file == @ceiling
  end
end
