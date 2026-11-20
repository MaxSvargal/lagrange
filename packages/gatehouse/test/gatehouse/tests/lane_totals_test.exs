defmodule Gatehouse.Tests.LaneTotalsTest do
  # protects: testing/FR-1291 - a prepush prints each lane's totals as it
  # ends and the ten serial rows that bounded its test step; a precommit five.
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{LaneTotals, SerialReport, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The printed lines reach this process through `Mix.Shell.Process`, which
  # `test_helper.exs` sets for the whole suite. `Mix.shell/1` is one setting
  # per VM: an async test that sets it on exit takes the shell from every test
  # that runs after it.

  defp module(dir, file, async?, tests) do
    path = Path.join(dir, file)
    File.mkdir_p!(Path.dirname(path))
    cases = Enum.map_join(1..tests, "\n", &"  test \"t#{&1}\", do: :ok")

    File.write!(path, """
    defmodule #{Macro.camelize(Path.basename(file, ".exs"))} do
      use ExUnit.Case, async: #{async?}
    #{cases}
    end
    """)
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1291/S1"
  test "a lane's totals as it ends in a prepush", %{tmp_dir: dir} do
    module(dir, "apps/a/test/one_test.exs", true, 4)
    module(dir, "apps/a/test/two_test.exs", true, 4)
    module(dir, "apps/a/test/three_test.exs", false, 2)
    log = Path.join(dir, "unit.log")
    File.write!(log, "..........\nFinished in 11.8 seconds\nResult: 10 passed\n")

    LaneTotals.print("prepush", "unit", "apps/a", [], log, 12_000, dir)

    assert lines() == ["lane unit: 10 tests, 2 async modules, 1 sync modules, 12 s"]

    LaneTotals.print("precommit", "unit", "apps/a", [], log, 12_000, dir)
    assert lines() == []
  end

  @tag scenario: "testing/FR-1291/S1"
  test "a lane of named files counts those files and a red result's total", %{tmp_dir: dir} do
    module(dir, "apps/a/test/one_test.exs", true, 4)
    module(dir, "apps/a/test/three_test.exs", false, 2)
    log = Path.join(dir, "unit.log")
    File.write!(log, "Result: 5/6 passed\nFailed: 1 test\n")

    LaneTotals.print("prepush", "unit", "apps/a", ["test/three_test.exs"], log, 3_400, dir)

    assert lines() == ["lane unit: 6 tests, 0 async modules, 1 sync modules, 3 s"]
  end

  defp twelve(dir) do
    store = Path.join(dir, "store/x-passes")

    files =
      for n <- 1..12 do
        file = "apps/a/test/m#{n}_test.exs"
        module(dir, file, false, 1)
        Store.record_duration(store, file, :plain, n * 1_000)
        Store.record_test_durations(store, file, %{"t1" => n * 1_000})
        file
      end

    {store, files}
  end

  defp rows(output),
    do: Enum.filter(output, &String.starts_with?(&1, "  "))

  @tag scenario: "testing/FR-1291/S2"
  test "a prepush prints ten serial rows, ranked as the report ranks them", %{tmp_dir: dir} do
    {store, files} = twelve(dir)

    SerialReport.print_step(files, dir, store, 1, "prepush")
    printed = rows(lines())

    ranked = SerialReport.rows(store, dir, 1, files) |> Enum.take(10)
    assert length(printed) == 10
    assert printed == Enum.map(tl(SerialReport.lines(ranked)), &("  " <> &1))
    assert SerialReport.step_rows("prepush") == 10
  end

  @tag scenario: "testing/FR-1291/S3"
  test "a precommit keeps five rows", %{tmp_dir: dir} do
    {store, files} = twelve(dir)

    SerialReport.print_step(files, dir, store, 1, "precommit")

    assert length(rows(lines())) == 5
    assert SerialReport.step_rows("precommit") == 5
    assert SerialReport.step_rows(nil) == 5
  end
end
