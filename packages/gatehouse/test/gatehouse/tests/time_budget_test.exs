# protects: testing/FR-1103/S1 S2 S3 S4 S5 S6 S7 - a hand-back whose diff makes a file slower than its row is refused
defmodule Gatehouse.Tests.TimeBudgetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Friction, GitFixture, Refusal}
  alias Gatehouse.Tests.TimeBudget

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @file_path "packages/foo/test/foo_test.exs"
  @other "packages/foo/test/other_test.exs"

  defp suite(dir, rows \\ "median:test/foo_test.exs 2000 # change: c\n") do
    File.mkdir_p!(Path.join(dir, "packages/foo"))
    File.write!(Path.join(dir, "packages/foo/test.ceiling"), "wall 60\n")
    File.write!(Path.join(dir, "packages/foo/time.ceiling"), rows)
    dir
  end

  defp rerun(times), do: fn file -> Map.fetch!(times, file) end

  defp judge(dir, opts) do
    TimeBudget.judge(
      dir,
      Keyword.merge(
        [
          durations: %{@file_path => 3100},
          selected: [@file_path],
          rerun: rerun(%{@file_path => 3000}),
          handback: true,
          mode: :enforce
        ],
        opts
      )
    )
  end

  defp outcome(dir, opts) do
    test = self()
    record = fn refusals -> send(test, {:recorded, refusals}) end
    dir |> judge(opts) |> TimeBudget.outcome(record: record)
  end

  @tag scenario: "testing/FR-1103/S1"
  test "a file the diff selects over its row, and over it again alone, refuses the hand-back",
       %{tmp_dir: dir} do
    suite(dir)

    assert {:error, message} = outcome(dir, [])
    assert message =~ @file_path
    assert message =~ "3100 ms"
    assert message =~ "2000 ms"
    assert message |> String.split("\n") |> List.last() == Refusal.fix("time_budget.slower")
  end

  @tag scenario: "testing/FR-1103/S2"
  test "a file under its row when rerun alone is a load effect: a warning, no refusal",
       %{tmp_dir: dir} do
    suite(dir)

    assert {:warned, text} = outcome(dir, rerun: rerun(%{@file_path => 1800}))
    assert text =~ @file_path
    assert text =~ "under load"
    refute_received {:recorded, _}
  end

  @tag scenario: "testing/FR-1103/S3"
  test "a file over its row that the diff does not select is listed and not refused",
       %{tmp_dir: dir} do
    suite(dir)

    reruns = fn file ->
      send(self(), {:reran, file})
      3000
    end

    assert {:warned, text} = outcome(dir, selected: [@other], rerun: reruns)
    assert text =~ @file_path
    assert text =~ "over budget"
    refute_received {:reran, _}
    refute_received {:recorded, _}
  end

  @tag scenario: "testing/FR-1103/S4"
  test "a new file with no row over two seconds is refused against two seconds",
       %{tmp_dir: dir} do
    suite(dir, "")

    assert {:error, message} =
             outcome(dir,
               durations: %{@other => 2900},
               selected: [@other],
               rerun: rerun(%{@other => 2900})
             )

    assert message =~ @other
    assert message =~ "2900 ms"
    assert message =~ "2000 ms"

    File.write!(Path.join(dir, "packages/foo/slow.baseline"), "test/other_test.exs\n")

    assert :ok =
             outcome(dir,
               durations: %{@other => 2900},
               selected: [@other],
               rerun: rerun(%{@other => 2900})
             )
  end

  @tag scenario: "testing/FR-1103/S5"
  test "a row raised with its change is the budget the step reads", %{tmp_dir: dir} do
    suite(dir, "median:test/foo_test.exs 3200 # change: some-change\n")

    assert :ok = outcome(dir, [])
    refute_received {:recorded, _}
  end

  @tag scenario: "testing/FR-1103/S6"
  test "the refusal is counted in the friction ledger under its key", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{"README.md" => "x\n"})
    suite(dir)

    assert {:error, _} =
             dir
             |> judge([])
             |> TimeBudget.outcome(record: &Friction.record(dir, "time_budget", &1))

    assert [row] = dir |> Friction.path() |> File.read!() |> List.wrap() |> Friction.rows()
    assert row.key == "time_budget.slower"
    assert row.fix == String.replace_prefix(Refusal.fix("time_budget.slower"), "fix: ", "")
    refute row.fix =~ "fix: "
  end

  @tag scenario: "testing/FR-1103/S7"
  test "outside a hand-back the file is reported and nothing is refused", %{tmp_dir: dir} do
    suite(dir)

    assert {:warned, text} = outcome(dir, handback: false)
    assert text =~ @file_path
    refute_received {:recorded, _}

    assert {:warned, text} = outcome(dir, mode: :report)
    assert text =~ "would refuse"
    refute_received {:recorded, _}
  end

  test "the environment picks the mode: report unless enforce, at hand-back only with GATEHOUSE_HANDBACK=1" do
    assert TimeBudget.mode(%{}) == :report
    assert TimeBudget.mode(%{"GATEHOUSE_TIME_BUDGET" => "report"}) == :report
    assert TimeBudget.mode(%{"GATEHOUSE_TIME_BUDGET" => "enforce"}) == :enforce
    refute TimeBudget.handback?(%{})
    assert TimeBudget.handback?(%{"GATEHOUSE_HANDBACK" => "1"})
  end

  test "a rerun's time is read from ExUnit's Finished line" do
    assert TimeBudget.finished_ms("....\nFinished in 3.1 seconds (0.0s async, 3.1s sync)\n") ==
             3100

    assert TimeBudget.finished_ms("no line") == nil
  end
end
