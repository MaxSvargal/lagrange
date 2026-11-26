# protects: testing/FR-1425 - outside a hand-back the time_budget step computes no selection
defmodule Gatehouse.Tests.TimeBudgetSelectionTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.TimeBudget

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @slow "packages/foo/test/foo_test.exs"

  defp judge(dir, handback?) do
    test = self()
    File.mkdir_p!(Path.join(dir, "packages/foo"))
    File.write!(Path.join(dir, "packages/foo/test.ceiling"), "wall 60\n")

    File.write!(
      Path.join(dir, "packages/foo/time.ceiling"),
      "median:test/foo_test.exs 2000 # change: c\n"
    )

    TimeBudget.judge(dir,
      durations: %{@slow => 3100},
      select: fn ->
        send(test, :selected)
        [@slow]
      end,
      rerun: fn file ->
        send(test, {:rerun, file})
        3000
      end,
      handback: handback?,
      mode: :enforce
    )
  end

  @tag scenario: "testing/FR-1425/S1"
  test "S1 outside a hand-back the selection is not computed and nothing is rerun", %{
    tmp_dir: dir
  } do
    judged = judge(dir, false)

    refute_received :selected
    refute_received {:rerun, _file}

    assert {:warned, text} = TimeBudget.outcome(judged, record: &flunk(inspect(&1)))
    assert text =~ @slow
    assert text =~ "reported, not refused"
  end

  @tag scenario: "testing/FR-1425/S2"
  test "S2 a hand-back selects once and reruns the file alone once", %{tmp_dir: dir} do
    assert %{refused: [%{file: @slow, rerun: 3000}], over: []} = judge(dir, true)

    assert_received :selected
    refute_received :selected
    assert_received {:rerun, @slow}
    refute_received {:rerun, _file}
  end
end
