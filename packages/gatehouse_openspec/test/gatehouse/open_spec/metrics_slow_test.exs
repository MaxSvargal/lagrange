defmodule Gatehouse.OpenSpec.MetricsSlowTest do
  # protects: the weekly report lists the ten slowest test files of the week, and a file over its budget all week or two weeks running gets one slow journal row a week (verification/FR-1150)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.HistoryFixture

  alias Gatehouse.Lessons
  alias Gatehouse.OpenSpec.Metrics.Slow
  alias Gatehouse.Tests.Store

  @week %{from: ~U[2026-11-02 00:00:00Z], to: ~U[2026-11-09 00:00:00Z]}
  @file_path "packages/p/test/a2_test.exs"

  defp week_label(date) do
    {year, week} = :calendar.iso_week_number(Date.to_erl(date))
    "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
  end

  defp record!(store, path, samples),
    do: for(ms <- samples, do: Store.record_duration(store, path, :plain, ms, 1.0))

  defp journal(ctx), do: Lessons.read(Lessons.journal(ctx.root, dir: ctx.cache))

  defp note(ctx, samples, before) do
    files = Slow.files(ctx.root, %{@file_path => samples})
    Slow.note(ctx.root, files, MapSet.new(before), @week, dir: ctx.cache)
  end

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

  describe "the slow journal row" do
    setup %{tmp_dir: dir} do
      root = Path.join(dir, "repo")
      File.mkdir_p!(root)
      repo!(root, "2026-10-01T00:00:00Z")
      File.mkdir_p!(Path.join(root, "openspec"))
      File.write!(Lessons.ledger(root), "")
      %{root: root, cache: Path.join(dir, "cache")}
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "verification/FR-1150/S2"
    test "a file over its budget in each of six runs appends one row costing the excess times six",
         ctx do
      assert note(ctx, List.duplicate(32_000, 6), []) == [@file_path]

      assert [
               %{
                 signature: "slow:packages/p/test/a2_test.exs",
                 source: "slow",
                 cost: 3,
                 date: "2026-11-02T00:00:00Z"
               }
             ] = journal(ctx)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "verification/FR-1150/S2"
    test "a file over its budget in only some runs of a week appends nothing", ctx do
      assert note(ctx, [32_000, 32_000, 32_000, 32_000, 32_000, 1_000], []) == []
      assert note(ctx, [32_000, 32_000], []) == []
      assert journal(ctx) == []
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "verification/FR-1150/S3"
    test "a second report of the same week appends no second row", ctx do
      assert note(ctx, List.duplicate(32_000, 6), []) == [@file_path]
      assert note(ctx, List.duplicate(32_000, 6), []) == []
      assert [_one] = journal(ctx)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "verification/FR-1150/S4"
    test "a file over its budget last week and under it this week appends no row", ctx do
      assert note(ctx, List.duplicate(1_500, 6), [@file_path]) == []
      assert journal(ctx) == []
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "verification/FR-1150/S4"
    test "a file over its budget last week and again this week appends a row", ctx do
      assert note(ctx, [32_000, 32_000], [@file_path]) == [@file_path]
      assert [%{cost: 1}] = journal(ctx)
    end
  end
end
