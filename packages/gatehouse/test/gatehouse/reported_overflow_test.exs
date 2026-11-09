# protects: testing/FR-059/S1 S2 S7 - a test tree's counts over their rows are reported to the diff that touched the tree
defmodule Gatehouse.ReportedOverflowTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{GitFixture, Touched}
  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp tree!(dir) do
    GitFixture.repo!(dir, %{
      "packages/p/test/a_test.exs" => """
      defmodule ATest do
        # Sync: compiles_modules
        use ExUnit.Case, async: false
        test "a", do: assert(true)
      end
      """,
      "packages/p/test.ceiling" => "lines 1\nsync 0\n"
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
  end

  defp ceilings(dir) do
    touched = Touched.files(dir)

    found =
      SuiteChecks.report(Path.join(dir, "packages/p"), Touched.under?(touched, ["packages/p"]))

    for {:ceiling, finding} <- found, do: finding
  end

  @tag scenario: "testing/FR-059/S1"
  test "a tree's counts over their rows are each reported, never failing", %{tmp_dir: dir} do
    tree!(dir)
    GitFixture.put!(dir, "packages/p/test/b_test.exs", "defmodule BTest, do: nil\n")
    GitFixture.commit!(dir, "tests")

    findings = ceilings(dir)
    assert {[], reported} = SuiteChecks.split(findings)

    assert Enum.map(reported, & &1.detail) == [
             "p: lines 6 > 1 in p/test.ceiling",
             "p: sync 1 > 0 in p/test.ceiling"
           ]

    assert {:warned, _} = Gatehouse.Gates.reported(Enum.map(reported, & &1.detail))
  end

  @tag scenario: "testing/FR-059/S2"
  test "a package's lines over its row are reported", %{tmp_dir: dir} do
    tree!(dir)
    GitFixture.put!(dir, "packages/p/lib/p.ex", "defmodule P, do: nil\n")

    assert [%{report: true, detail: "p: lines 5 > 1 in p/test.ceiling"} | _] = ceilings(dir)
  end

  @tag scenario: "testing/FR-059/S7"
  test "someone else's overrun is not this diff's finding", %{tmp_dir: dir} do
    tree!(dir)
    GitFixture.put!(dir, "packages/q/lib/q.ex", "defmodule Q, do: nil\n")
    GitFixture.commit!(dir, "q")

    assert ceilings(dir) == []
  end
end
