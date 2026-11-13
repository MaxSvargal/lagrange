defmodule Mix.Tasks.LagrangeTestKit.TierTableTest do
  @moduledoc """
  The doc's tier table is the registry: a hand-edited cell fails naming its
  row, `--write` restores it, and an undeclared or missing row is named.
  """
  # protects: testing/FR-031
  use ExUnit.Case, async: true

  alias Mix.Tasks.LagrangeTestKit.TierTable

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tiers [
    %{tag: :soak, needs: "nothing, time", turned_on: "`SOAK=1`", runs_in: "the web lane"},
    %{tag: :a11y, needs: "a browser driver", turned_on: "`A11Y=1`", runs_in: "the web lane"}
  ]

  defp doc(rows) do
    """
    # Testing

    | Tag | Needs | Turned on by | Runs in |
    | --- | --- | --- | --- |
    #{Enum.join(rows, "\n")}

    A tier that runs nowhere is a deleted test.
    """
  end

  @tag scenario: "testing/FR-031/S4"
  @tag subject: "testing/FR-031/S4/the-doc-table-is-the-registry"
  test "a hand-edited switch fails naming its row, and --write restores it", %{tmp_dir: dir} do
    tiers = LagrangeTestKit.Tiers.all()
    [first | _] = tiers
    path = Path.join(dir, "testing.md")
    File.write!(path, TierTable.write(doc([]), tiers))
    assert TierTable.drift(File.read!(path), tiers) == []

    edited =
      String.replace(
        File.read!(path),
        "| #{first.turned_on} |",
        "| `HAND_EDITED=1` |",
        global: false
      )

    File.write!(path, edited)

    error = assert_raise Mix.Error, fn -> TierTable.run(["--doc", path]) end
    assert error.message =~ ":#{first.tag} -- the row reads"
    assert error.message =~ "HAND_EDITED"

    TierTable.run(["--doc", path, "--write"])
    assert TierTable.drift(File.read!(path), tiers) == []
    assert File.read!(path) =~ "A tier that runs nowhere is a deleted test."
  end

  @tag subject: "Mix.Tasks.LagrangeTestKit.TierTable/undeclared-and-missing-rows"
  test "a row of an undeclared tag and a declared tier with no row are both named" do
    table =
      doc(["| `:soak` | nothing, time | `SOAK=1` | the web lane |", "| `:sooak` | x | y | z |"])

    assert TierTable.drift(table, @tiers) == [
             "  :sooak -- a row with no declared tier",
             "  :a11y -- declared with no row"
           ]

    assert TierTable.drift(TierTable.write(table, @tiers), @tiers) == []
  end
end
