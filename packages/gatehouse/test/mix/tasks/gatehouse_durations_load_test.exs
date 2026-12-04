defmodule Mix.Tasks.GatehouseDurationsLoadTest do
  @moduledoc """
  `mix gatehouse.durations` reports the load its samples were taken under
  (`testing/FR-1364`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1364: the report shows a row's typical and raw time and lists loaded rows

  alias Gatehouse.Tests.Store
  alias Mix.Tasks.Gatehouse.Durations

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp record(store, file, samples) do
    for {ms, factor} <- samples, do: Store.record_duration(store, file, :plain, ms, factor)
  end

  defp report(dir, store, args) do
    assert :ok = Durations.run(args ++ ["--root", dir, "--store", store])
    lines(dir, [])
  end

  defp lines(dir, acc) do
    receive do
      {:mix_shell, :info, [line]} -> lines(dir, [line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "testing/FR-1364/S1"
  test "the report shows raw and typical times", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    record(store, "a_test.exs", [{100_000, 1.0}, {300_000, 3.0}, {110_000, 1.0}])

    assert [line] = report(dir, store, [])
    assert line =~ "100000 ms"
    assert line =~ "raw 110000 ms"
    assert line =~ "factor 1.0"
    assert line =~ "a_test.exs"
  end

  @tag scenario: "testing/FR-1364/S2"
  test "loaded rows are listed", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    record(store, "busy_test.exs", [{90_000, 2.5}, {90_000, 3.0}, {90_000, 4.0}])
    record(store, "mixed_test.exs", [{90_000, 1.0}, {90_000, 3.0}, {90_000, 3.0}])

    assert [line] = report(dir, store, ["--loaded"])
    assert line =~ "busy_test.exs"
    refute line =~ "mixed_test.exs"
  end
end
