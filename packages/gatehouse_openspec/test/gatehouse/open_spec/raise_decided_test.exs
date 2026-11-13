# protects: verification/FR-1093/S2 S3 - a raised limit row names a change that exists and whose design decided it
defmodule Gatehouse.OpenSpec.RaiseDecidedTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.Bookkeeping.Raises
  alias Gatehouse.OpenSpec.RaiseDecided

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @row "docs/agents/conventions.md"

  defp lane!(root, design) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [],
        bookkeeping: [
          kinds: [bytes: ["**/bytes.ceiling"]],
          ratchets: [{"docs/agents/bytes.ceiling", owner: "@ana", band: {10, 512}}]
        ]
      )
    )

    put(root, "docs/agents/bytes.ceiling", "#{@row} 17078\n")
    change(root, "grow-the-conventions", %{"design.md" => design})
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))

    put(
      root,
      "docs/agents/bytes.ceiling",
      "#{@row} 19000  # change: grow-the-conventions\n"
    )

    commit(root, "raise the row")
  end

  @tag scenario: "verification/FR-1093/S2"
  test "a raise a change decided passes the gate and the check", %{tmp_dir: root} do
    lane!(root, "## Decisions\n\n`#{@row}` grows to 19000 bytes.\n")

    assert Raises.findings(root) == []
    assert RaiseDecided.findings(root) == []
    assert RaiseDecided in Gatehouse.OpenSpec.checks()
  end

  @tag scenario: "verification/FR-1093/S3"
  test "a change that never decided it fails, naming the change and the file", %{tmp_dir: root} do
    lane!(root, "## Decisions\n\nNothing about rows.\n")

    assert [finding] = RaiseDecided.findings(root)
    assert finding.blocking
    assert finding.file == "docs/agents/bytes.ceiling"
    assert finding.message =~ "`grow-the-conventions`"
    assert finding.message =~ "`#{@row}`"
  end

  test "a change neither open nor archived fails", %{tmp_dir: root} do
    lane!(root, "`#{@row}`\n")
    File.rm_rf!(Path.join(root, "openspec/changes/grow-the-conventions"))

    assert [finding] = RaiseDecided.findings(root)
    assert finding.message =~ "neither open nor archived"
  end

  test "an archived change's design counts", %{tmp_dir: root} do
    lane!(root, "`#{@row}`\n")

    File.rename!(
      Path.join(root, "openspec/changes/grow-the-conventions"),
      Path.join(root, "openspec/changes/archive/2026-11-01-grow-the-conventions")
      |> tap(&File.mkdir_p!(Path.dirname(&1)))
    )

    assert RaiseDecided.findings(root) == []
  end
end
