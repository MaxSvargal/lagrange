# protects: verification/FR-1090/S1 S2 S3 S4 - a limit row carries a band and falls only past two bands
defmodule Gatehouse.BookkeepingBandTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping
  alias Gatehouse.DocRules.Limits

  @bytes {10, 512}

  defp lowered(line, measure, band),
    do: Bookkeeping.lower_line(:bytes, Bookkeeping.row(:bytes, line), measure, band)

  @tag scenario: "verification/FR-1090/S1"
  test "small growth inside the row passes" do
    docs = [{"docs/a.md", String.duplicate("a", 8700)}]
    assert Limits.check(docs, %{"docs/a.md" => 8800}, "the byte ceiling").notes == []
  end

  @tag scenario: "verification/FR-1090/S2"
  test "a small shrink leaves the row" do
    assert lowered("docs/a.md 8800", 7900, @bytes) == "docs/a.md 8800"
  end

  @tag scenario: "verification/FR-1090/S3"
  test "a large shrink lowers to measure plus band" do
    assert Bookkeeping.band_width(@bytes, 6000) == 600
    assert lowered("docs/a.md 8800", 6000, @bytes) == "docs/a.md 6600"
  end

  @tag scenario: "verification/FR-1090/S3"
  test "the floor is the band of a small measure" do
    assert Bookkeeping.band_width(@bytes, 3000) == 512
    assert lowered("docs/a.md 5000", 3000, @bytes) == "docs/a.md 3512"
  end

  @tag scenario: "verification/FR-1090/S4"
  test "a headroom count is a floor" do
    band = Bookkeeping.band(owner: "@ana", headroom: 80)
    assert band == {0, 80}
    row = Bookkeeping.row(:keyed, "lines 1000")

    assert Bookkeeping.lower_line(:keyed, row, 800, band) == "lines 880"
    assert Bookkeeping.lower_line(:keyed, row, 950, band) == "lines 1000"
  end

  test "an entry's band, headroom or ratchet reads as a band" do
    assert Bookkeeping.band(band: {10, 512}, headroom: 3) == {10, 512}
    assert Bookkeeping.band(ratchet: :down) == {0, 0}
    assert Bookkeeping.band(nil) == {0, 0}
  end
end
