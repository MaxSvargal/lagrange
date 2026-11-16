# protects: verification/FR-1092/S5 S6 - the owner report lists every overrun with its band and owner
defmodule Gatehouse.LimitsReportTest do
  use ExUnit.Case, async: true

  import Gatehouse.DocsRepo, only: [lane!: 2, sized: 1]

  alias Gatehouse.Limits

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp two_over!(dir) do
    lane!(dir, %{
      "docs/agents/read.md" => sized(2000),
      "docs/agents/big.md" => sized(5000),
      "docs/bytes.ceiling" =>
        "CLAUDE.md 600\ndocs/agents/big.md 4000  # owner: @bo until: 2027-01-01\ndocs/agents/read.md 1000\n"
    })
  end

  @tag scenario: "verification/FR-1092/S5"
  test "the owner report lists every overrun, the more-read doc first", %{tmp_dir: dir} do
    two_over!(dir)
    lines = Limits.lines(dir, %{"docs/agents/read.md" => 30, "docs/agents/big.md" => 2})

    assert "  docs/bytes.ceiling: band 10% or 512, owner @ana" in lines

    assert "limits: docs over their rows, ordered by size times the sessions that read them" in lines

    assert Enum.filter(lines, &(&1 =~ "bytes, row")) == [
             "  docs/agents/read.md: 2000 bytes, row 1000, owner @ana",
             "  docs/agents/big.md: 5000 bytes, row 4000, owner @bo"
           ]
  end

  @tag scenario: "verification/FR-1092/S6"
  test "with no reads the docs are ordered by size, saying so", %{tmp_dir: dir} do
    two_over!(dir)
    Limits.main([], dir)

    assert_received {:mix_shell, :info,
                     [
                       "limits: docs over their rows, ordered by size; no session reads were found"
                     ]}

    assert Enum.filter(Limits.lines(dir), &(&1 =~ "bytes, row")) == [
             "  docs/agents/big.md: 5000 bytes, row 4000, owner @bo",
             "  docs/agents/read.md: 2000 bytes, row 1000, owner @ana"
           ]
  end
end
