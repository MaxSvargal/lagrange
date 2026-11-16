# protects: verification/FR-1093/S1 S4, testing/FR-059/S5 - a limit row rises only with the change that decided it, and no trailer is read
defmodule Gatehouse.BookkeepingRaiseTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.Raises
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  [
    bookkeeping: [
      kinds: [bytes: ["**/bytes.ceiling"]],
      ratchets: [{"docs/agents/bytes.ceiling", owner: "@ana", band: {10, 512}}]
    ]
  ]
  """

  defp lane!(dir, rows) do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => @config,
      "docs/agents/bytes.ceiling" => "# Bytes per doc.\n" <> rows
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
  end

  @tag scenario: "verification/FR-1093/S1"
  test "a raise without a tail fails, naming the row and the tail", %{tmp_dir: dir} do
    lane!(dir, "docs/agents/conventions.md 17078\n")

    GitFixture.put!(
      dir,
      "docs/agents/bytes.ceiling",
      "# Bytes per doc.\ndocs/agents/conventions.md 19000\n"
    )

    GitFixture.commit!(dir, "raise in an earlier commit of the lane")

    assert [finding] = Raises.findings(dir)
    assert finding.blocking
    assert finding.file == "docs/agents/bytes.ceiling"
    assert finding.line == 2
    assert finding.message =~ "`docs/agents/conventions.md` rose from 17078 to 19000"
    assert finding.message =~ "`# change: <id>`"
  end

  test "a raise with a tail is listed with its change and is no finding", %{tmp_dir: dir} do
    lane!(dir, "docs/agents/conventions.md 17078\n")

    GitFixture.put!(
      dir,
      "docs/agents/bytes.ceiling",
      "# Bytes per doc.\ndocs/agents/conventions.md 19000  # change: grow-the-conventions\n"
    )

    assert Raises.findings(dir) == []
    assert [%{change: "grow-the-conventions", from: "17078", to: "19000"}] = Raises.raised(dir)
  end

  @tag scenario: "verification/FR-1093/S4"
  test "a new row needs no tail, and a lowered one is no raise", %{tmp_dir: dir} do
    lane!(dir, "docs/agents/conventions.md 17078\n")

    GitFixture.put!(
      dir,
      "docs/agents/bytes.ceiling",
      "# Bytes per doc.\ndocs/agents/conventions.md 16000\ndocs/agents/new.md 3000\n"
    )

    assert Raises.findings(dir) == []
  end

  test "on the base itself no raise is read", %{tmp_dir: dir} do
    lane!(dir, "docs/agents/conventions.md 17078\n")
    GitFixture.git!(dir, ["checkout", "-q", "main"])
    GitFixture.put!(dir, "docs/agents/bytes.ceiling", "docs/agents/conventions.md 19000\n")

    assert Raises.findings(dir) == []
  end

  @tag scenario: "testing/FR-059/S5"
  test "no check reads a raise trailer or counts raising commits" do
    sources =
      Path.wildcard(Path.expand("../../../*/lib/**/*.ex", __DIR__)) ++
        Path.wildcard(Path.expand("../../../../ops/lib/**/*.ex", __DIR__))

    assert length(sources) > 100

    for path <- sources, text = File.read!(path) do
      refute text =~ "Ratchet-Raise", path
      refute text =~ "ratchet raises explained", path
      refute text =~ "ratchet raise counts", path
    end
  end
end
