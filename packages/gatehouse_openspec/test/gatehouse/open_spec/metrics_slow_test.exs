defmodule Gatehouse.OpenSpec.MetricsSlowTest do
  # protects: the weekly report lists the ten slowest test files of the week with median, budget, runs and share (verification/FR-1150)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.HistoryFixture

  alias Gatehouse.OpenSpec.Metrics.Slow
  alias Gatehouse.Tests.Store

  defp week_label(date) do
    {year, week} = :calendar.iso_week_number(Date.to_erl(date))
    "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
  end

  defp record!(store, path, samples),
    do: for(ms <- samples, do: Store.record_duration(store, path, :plain, ms, 1.0))

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1150/S1"
  test "the report lists ten files by total run time with median, budget, runs and share", %{
    tmp_dir: dir
  } do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    repo!(root, DateTime.to_iso8601(DateTime.add(DateTime.utc_now(), -30, :day)))
    File.mkdir_p!(Path.join(root, "packages/p"))
    File.write!(Path.join(root, "packages/p/time.ceiling"), "median:test/f12_test.exs 13000\n")
    store = Path.join(dir, "store")

    for i <- 1..12, do: record!(store, "packages/p/test/f#{i}_test.exs", [i * 1000, i * 1000])

    out =
      capture_io(fn ->
        Mix.Tasks.Gatehouse.Metrics.run(
          ~w(--no-ingest --base main --repo #{root} --store #{store}) ++
            ["--week", week_label(Date.utc_today()), "--targets", Path.join(dir, "none.tsv")]
        )
      end)

    [_head | rows] =
      out
      |> String.split("\n")
      |> Enum.drop_while(&(not String.starts_with?(&1, "Slowest test files, repo:")))
      |> Enum.take(11)

    assert length(rows) == 10

    assert Enum.map(rows, &(Regex.run(~r/\S+$/, &1) |> hd())) ==
             for(i <- 12..3//-1, do: "packages/p/test/f#{i}_test.exs")

    assert hd(rows) =~ ~r/24\.0 s  median 12000 ms  budget 13000 ms  2 runs  15%/
    assert Enum.at(rows, 1) =~ ~r/22\.0 s  median 11000 ms  budget 2000 ms  2 runs  14%/
    refute out =~ "/f2_test.exs"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1150/S1"
  test "a row that took no sample in the week is not in the week", %{tmp_dir: dir} do
    store = Path.join(dir, "store")
    record!(store, "packages/p/test/a_test.exs", [3000])
    today = DateTime.utc_now()
    week = %{from: DateTime.add(today, -1, :day), to: DateTime.add(today, 1, :day)}
    earlier = %{from: DateTime.add(today, -9, :day), to: DateTime.add(today, -2, :day)}

    assert Slow.runs(store, week) == %{"packages/p/test/a_test.exs" => [3000]}
    assert Slow.runs(store, earlier) == %{}
  end
end
