# protects: testing/FR-1425/S1 S2 - the time budget step computes no selection outside a hand-back
defmodule Gatehouse.Tests.TimeBudgetSelectionTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.TimeBudget

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @file_path "packages/foo/test/foo_test.exs"

  defp suite(dir) do
    File.mkdir_p!(Path.join(dir, "packages/foo"))
    File.write!(Path.join(dir, "packages/foo/test.ceiling"), "wall 60\n")

    File.write!(
      Path.join(dir, "packages/foo/time.ceiling"),
      "median:test/foo_test.exs 2000 # change: c\n"
    )

    dir
  end

  defp counting do
    calls = :counters.new(2, [])

    select = fn ->
      :counters.add(calls, 1, 1)
      [@file_path]
    end

    rerun = fn file ->
      :counters.add(calls, 2, 1)
      send(self(), {:reran, file})
      3000
    end

    {calls, select, rerun}
  end

  defp judge(dir, select, rerun, handback) do
    TimeBudget.judge(dir,
      durations: %{@file_path => 3100},
      select: select,
      rerun: rerun,
      handback: handback,
      mode: :report
    )
  end

  @tag scenario: "testing/FR-1425/S1"
  test "a precommit calls no selection, reruns nothing and reports the file", %{tmp_dir: dir} do
    suite(dir)
    {calls, select, rerun} = counting()

    judged = judge(dir, select, rerun, false)

    assert :counters.get(calls, 1) == 0
    assert :counters.get(calls, 2) == 0
    refute_received {:reran, _}
    assert [%{file: @file_path, rerun: nil}] = judged.over

    assert {:warned, text} = TimeBudget.outcome(judged, record: fn _ -> flunk("recorded") end)
    assert text =~ @file_path
    assert text =~ "reported, not refused"
  end

  @tag scenario: "testing/FR-1425/S2"
  test "a hand-back calls the selection once and reruns the selected file alone once",
       %{tmp_dir: dir} do
    suite(dir)
    {calls, select, rerun} = counting()

    judged = judge(dir, select, rerun, true)

    assert :counters.get(calls, 1) == 1
    assert :counters.get(calls, 2) == 1
    assert_received {:reran, @file_path}
    assert judged.over == []
    assert [%{file: @file_path, rerun: 3000}] = judged.would_refuse
  end
end
