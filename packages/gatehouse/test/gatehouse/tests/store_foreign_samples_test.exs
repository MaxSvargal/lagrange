defmodule Gatehouse.Tests.StoreForeignSamplesTest do
  @moduledoc """
  A timing store shared across trees holds rows another tree's code wrote:
  the factored `{:at_load, ms, factor}` sample is read as its scaled time, and
  a sample of a shape the reader does not know, or with a non-integer time,
  counts as absent (`Gatehouse.Tests.Store`).
  """
  use ExUnit.Case, async: true
  # guards: step affected plans over a shared seat store whatever shape another tree recorded

  alias Gatehouse.Tests.{Affected, Lanes, Prediction, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"ops", "ops", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @files [
    "ops/test/a_test.exs",
    "ops/test/b_test.exs",
    "ops/test/c_test.exs",
    "ops/test/d_test.exs"
  ]

  defp project!(tmp) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "foreign-test-passes"]]
    """)

    for path <- @files do
      async = if path == "ops/test/a_test.exs", do: ", async: true", else: ""
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))

      File.write!(
        Path.join(dir, path),
        ~s(defmodule T do\n  use ExUnit.Case#{async}\n  test "t" do\n    :ok\n  end\nend\n)
      )
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir)}
  end

  defp write_row!(store, test, tier, kept) do
    dir = Store.beside(store, "durations")
    File.mkdir_p!(dir)
    name = :sha256 |> :crypto.hash("#{tier}:#{test}") |> Base.encode16(case: :lower)
    File.write!(Path.join(dir, name), :erlang.term_to_binary({test, tier, kept}))
  end

  defp foreign_store!(store) do
    write_row!(store, "ops/test/a_test.exs", :plain, [{:at_load, 8_000, 2.0}, 900])
    write_row!(store, "ops/test/b_test.exs", :plain, [1.5, 3_000])
    write_row!(store, "ops/test/c_test.exs", :plain, {:weird, :row})
    write_row!(store, "ops/test/d_test.exs", :plain, [{:at_load, 6_000, 1.0}])
    write_row!(store, "ops/test/a_test.exs", :tests, {:at_load, %{"t" => 13_748}, 1.0})
    write_row!(store, "ops/test/b_test.exs", :tests, {:unknown, %{"t" => 1}})
    write_row!(store, "ops/test/b_test.exs", :machine_global, [{:other, 1, 2, 3}, 2.5])
    write_row!(store, "ops", :prediction, [{:at_load, {1_000, 2_000, 4_000}, 2.0}, {:bad}])
    write_row!(store, "pkg", :prediction, [{1_000, 1_500, 1_200}])
    write_row!(store, "ops", :lane, [{:at_load, 10_000, 2.0}])
  end

  @tag subject: "Gatehouse.Tests.Store/reads-foreign-samples"
  test "known rows keep their values and unknown samples are absent", %{tmp_dir: tmp} do
    {_root, store} = project!(tmp)
    foreign_store!(store)

    assert Store.durations(store, :plain) == %{
             "ops/test/a_test.exs" => 4_000,
             "ops/test/b_test.exs" => 3_000,
             "ops/test/d_test.exs" => 6_000
           }

    assert Store.samples(store, :machine_global) == %{}
    assert Store.durations(store, :lane) == %{"ops" => 5_000}
    assert Store.test_durations(store) == %{"ops/test/a_test.exs t" => 13_748}

    assert Prediction.rows(store) == %{
             "ops" => [{1_000, 2_000, 2_000}],
             "pkg" => [{1_000, 1_500, 1_200}]
           }
  end

  @tag subject: "Gatehouse.Tests.Store/reads-foreign-samples"
  test "the planner plans over a store holding foreign rows", %{tmp_dir: tmp} do
    {root, store} = project!(tmp)
    foreign_store!(store)
    durations = Store.durations(store, :plain)

    assert Affected.async_weighted(durations, @files -- ["ops/test/c_test.exs"], root, 2)[
             "ops/test/a_test.exs"
           ] == 2_000

    assert [{_, _} | _] = Affected.balanced(@files, durations, 2)

    selection = %{
      tests: @files,
      machine_global: MapSet.new(),
      ranks: Map.new(Enum.with_index(@files, 1)),
      run: nil
    }

    lanes = Lanes.affected_lanes(Table, root, selection, cap: 20)

    planned =
      lanes
      |> Enum.flat_map(fn {_name, _dir, args, _env} -> args end)
      |> Enum.filter(&String.ends_with?(&1, "_test.exs"))
      |> Enum.sort()

    assert planned == Enum.map(@files, &String.replace_prefix(&1, "ops/", ""))
  end

  @tag subject: "Gatehouse.Tests.Store/refuses-unknown-samples"
  test "record_duration skips a sample of no known shape", %{tmp_dir: tmp} do
    {_root, store} = project!(tmp)
    Store.record_duration(store, "ops/test/b_test.exs", :plain, 3_000)

    assert Store.record_duration(store, "ops/test/b_test.exs", :plain, 2.5) == :skipped
    assert Store.record_duration(store, "ops/test/x_test.exs", :plain, {:weird, 1}) == :skipped
    assert Store.record_duration(store, "ops", :prediction, {1, 2.0, 3}) == :skipped
    assert Store.record_test_durations(store, "ops/test/b_test.exs", %{"t" => 1.5}) == :skipped

    assert Store.durations(store, :plain) == %{"ops/test/b_test.exs" => 3_000}
    assert Store.durations(store, :tests) == %{}

    assert Store.record_duration(store, "ops/test/b_test.exs", :plain, 1_000) == :ok
    assert Store.record_duration(store, "ops", :prediction, {1, 2, 3}) == :ok
    assert Store.durations(store, :plain) == %{"ops/test/b_test.exs" => 3_000}
    assert Store.samples(store, :plain) == %{"ops/test/b_test.exs" => [1_000, 3_000]}
    assert Prediction.rows(store) == %{"ops" => [{1, 2, 3}]}
  end
end
