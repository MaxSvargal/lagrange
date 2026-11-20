defmodule LagrangeGen.TestHygieneSyncTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.TestHygiene

  @tree [
    """
    defmodule AsyncTest do
      use MyApp.DataCase, async: true
    end
    """,
    """
    defmodule SaysNothingTest do
      use MyApp.DataCase
    end
    """,
    """
    defmodule PlainTest do
      use ExUnit.Case, async: false
    end
    """
  ]

  @with_reason """
  defmodule FixedPathTest do
    use MyApp.DataCase, async: false, reason: "writes a fixed path"
  end
  """

  @without_reason """
  defmodule SharedTest do
    use MyApp.ConnCase, async: false
  end
  """

  defp count(sources),
    do: sources |> Enum.flat_map(&TestHygiene.findings(&1, [:sync_no_reason])) |> length()

  @tag scenario: "testing/FR-1098/S2"
  test "an opt-out with a reason counts nothing" do
    assert TestHygiene.findings(@with_reason, [:sync_no_reason]) == []
    assert count([@with_reason | @tree]) == count(@tree)
  end

  @tag scenario: "testing/FR-1098/S3"
  test "an opt-out with no reason is one more on the row, named on its use line" do
    assert count(@tree) == 0
    assert count([@without_reason | @tree]) == count(@tree) + 1

    assert [%{line: 2, rule: :sync_no_reason, instead: instead, hint: hint}] =
             TestHygiene.findings(@without_reason, [:sync_no_reason])

    assert instead =~ "reason:"
    assert hint =~ "runs async"
  end
end
