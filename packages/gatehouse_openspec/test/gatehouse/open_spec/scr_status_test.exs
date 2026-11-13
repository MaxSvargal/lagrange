defmodule Gatehouse.OpenSpec.ScrStatusTest do
  # protects: an SCR's status is one of four words and a decided SCR names its author, date and rationale (verification/FR-1121)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{PersonQueue, ScrStatus}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp scr(status, decision \\ nil) do
    """
    # SCR-001: a requirement cannot be met

    Status: #{status}

    Recommended: accept the proposed text.

    ## Trigger

    Signature: contradiction
    """ <> if(decision, do: "\n## Decision\n\n" <> decision, else: "")
  end

  @decision "By: owner\nDate: 2026-11-05\nRationale: the text reads the same.\n"

  defp setup_root(root, openspec \\ []) do
    put(
      root,
      ".gatehouse.exs",
      inspect([extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]] ++ openspec],
        limit: :infinity
      )
    )
  end

  defp findings(root), do: root |> ScrStatus.findings() |> messages()

  @tag scenario: "verification/FR-1121/S1"
  test "the four words pass", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "scr/001-proposed.md" => scr("proposed"),
      "scr/002-accepted.md" => scr("accepted", @decision),
      "scr/003-rejected.md" => scr("rejected", @decision),
      "scr/004-superseded.md" =>
        scr("superseded", @decision <> "Superseded-by: openspec/changes/a/scr/002-accepted.md\n")
    })

    assert findings(root) == []
    assert ScrStatus in Gatehouse.OpenSpec.checks()
  end

  @tag scenario: "verification/FR-1121/S2"
  test "an old word fails", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "scr/001-decided.md" => scr("decided", @decision),
      "scr/002-near.md" => scr("accepted-ish", @decision),
      "scr/003-superseded.md" => scr("superseded", @decision)
    })

    change(root, "archive/2026-01-01-b", %{"scr/001-old.md" => scr("decided")})

    assert [decided, near, superseded, archived] = ScrStatus.findings(root)
    assert archived.file == "openspec/changes/archive/2026-01-01-b/scr/001-old.md"
    assert archived.advisory
    assert decided.file == "openspec/changes/a/scr/001-decided.md"
    refute decided.advisory
    assert decided.message =~ "`Status: decided`"
    assert decided.message =~ "proposed, accepted, rejected or superseded"
    assert decided.message =~ "mix gatehouse.needs_person --migrate"
    assert near.message =~ "`Status: accepted-ish`"
    assert superseded.message =~ "`Superseded-by:`"
  end

  @tag scenario: "verification/FR-1121/S3"
  test "a decision without its author", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "scr/001-x.md" => scr("accepted", "Date: 2026-11-05\nRationale: the text reads the same.\n")
    })

    assert [message] = findings(root)
    assert message =~ "openspec/changes/a/scr/001-x.md"
    assert message =~ "lacks `By:`"
    refute message =~ "`Date:`"
  end

  @tag scenario: "verification/FR-1121/S4"
  test "a product's own word", %{tmp_dir: root} do
    git_init(root)
    setup_root(root, scr_statuses: %{"approved-by-owner" => "accepted"})
    change(root, "a", %{"scr/001-x.md" => scr("approved-by-owner", @decision)})
    commit(root, "tree")

    assert findings(root) == []
    assert PersonQueue.items(root, scope: :changes) == []
  end
end
