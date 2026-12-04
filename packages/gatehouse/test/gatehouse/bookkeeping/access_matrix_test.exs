# protects: verification/FR-1234/S4 - an access matrix row loosens only with a change
defmodule Gatehouse.Bookkeeping.AccessMatrixTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping
  alias Gatehouse.Bookkeeping.Raises
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @matrix "apps/shop/access.matrix"
  @row "Shop.Note.update\tviewer\tactive"

  defp lane!(dir) do
    GitFixture.repo!(dir, %{@matrix => "# matrix\n#{@row}\trefuse\n"})
    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
  end

  test "access.matrix is a lock keyed by its first three columns, and derived.lock a register" do
    settings = Bookkeeping.build(kinds: [scalar: ["**/*.ceiling"]])

    assert Bookkeeping.kind(@matrix, settings) == :lock
    assert Bookkeeping.kind("apps/shop/derived.lock", settings) == :register
    assert Bookkeeping.row(:lock, "#{@row}\tallow").key == @row
    assert Bookkeeping.ratchet(@matrix, settings)[:ratchet] == :down
  end

  @tag scenario: "verification/FR-1234/S4"
  test "a row turned from refuse to allow with no change tail fails naming the row",
       %{tmp_dir: dir} do
    lane!(dir)
    GitFixture.put!(dir, @matrix, "# matrix\n#{@row}\tallow\n")

    assert [finding] = Raises.findings(dir)
    assert finding.file == @matrix
    assert finding.line == 2
    assert finding.message =~ "rose from refuse to allow"
  end

  @tag scenario: "verification/FR-1234/S4"
  test "a loosening with a change tail, or a tightening, is no finding", %{tmp_dir: dir} do
    lane!(dir)
    GitFixture.put!(dir, @matrix, "#{@row}\tallow  # change: open-notes\n")
    assert Raises.findings(dir) == []

    GitFixture.put!(dir, @matrix, "#{@row}\trefuse\n")
    assert Raises.findings(dir) == []
  end
end
