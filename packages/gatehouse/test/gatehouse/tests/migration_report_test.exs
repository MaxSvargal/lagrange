defmodule Gatehouse.Tests.MigrationReportTest do
  @moduledoc """
  `mix gatehouse.migration_report` measures the test files a diff changes on the base tree and on
  the tip tree and fails a migration that is slower, flakier or weaker (`testing/FR-1623`). The
  runs of the files and the mutation runs are stubbed through the `:runner` and
  `:mutation_runner` options: the stub writes the durations store as the recorder does, and the
  report reads seconds and test counts from it. Lines and assertion lines come from real git, the
  covered modules from the closure graph.
  """
  # protects: testing/FR-1623 - a test migration is measured file by file and fails when it is slower, flaky or weaker
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Mutation.Mutant
  alias Gatehouse.Tests.{MigrationReport, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @file_path "test/shop_test.exs"

  @mix """
  defmodule Shop.MixProject do
    use Mix.Project
    def project, do: [app: :shop, version: "0.1.0"]
  end
  """

  @lib_base """
  defmodule Shop do
    def total(list), do: Enum.sum(list)
  end
  """

  @lib_tip """
  defmodule Shop do
    def total(list), do: Enum.sum(list)
    def count(list), do: length(list)
  end
  """

  @base """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
    end
  end
  """

  @tip """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      Process.sleep(200)
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
    end

    test "negatives" do
      assert Shop.total([-1]) == -1
    end
  end
  """

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[mutation: [sources: [\"lib/**/*.ex\"]]]\n",
      "mix.exs" => @mix,
      "lib/shop.ex" => @lib_base,
      @file_path => @base
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @file_path, @tip)
    put!(dir, "lib/shop.ex", @lib_tip)
    commit!(dir, "migrate")
    :ok
  end

  # What a `mix test` of the file under the recorder leaves in the store its run file names.
  defp record(env, file, ms, tests) do
    {_, path} = List.keyfind(env, "GATEHOUSE_TEST_PASSES", 0)
    run = path |> File.read!() |> :erlang.binary_to_term()
    Store.record_duration(run.store, file, :plain, ms)
    Store.record_test_durations(run.store, file, Map.new(1..tests, &{"test #{&1}", 1}))
  end

  # `sides`: `%{base: %{ms: [..3], tests: n, failed: [..3 booleans]}, tip: ...}`; the tip is `dir`.
  defp runner(dir, sides) do
    fn at, target, seed, env ->
      side = if at == dir, do: sides.tip, else: sides.base
      n = Process.get({:run, side}, 0)
      Process.put({:run, side}, n + 1)
      failed? = Enum.at(side.failed, n, false)
      if not failed?, do: record(env, target, Enum.at(side.ms, n), side.tests)

      failures =
        if failed?, do: [%{test: "test totals (ShopTest)", file: target, detail: ""}], else: []

      %{seed: seed, status: if(failed?, do: 2, else: 0), failures: failures, tail: ""}
    end
  end

  defp mutation_runner(dir, base, tip) do
    fn _mutants, root, _opts ->
      List.duplicate(%Mutant{outcome: :survived}, if(root == dir, do: tip, else: base))
    end
  end

  defp run(dir, sides, mutants \\ {0, 0}) do
    {base, tip} = mutants

    MigrationReport.run(dir,
      base: "main",
      runner: runner(dir, sides),
      mutation_runner: mutation_runner(dir, base, tip)
    )
  end

  defp same(tests), do: %{ms: [1000, 1000, 1000], tests: tests, failed: [false, false, false]}

  @tag scenario: "testing/FR-1623/S1"
  test "a file 200 ms slower fails the report with both medians, and the total holds both trees",
       %{tmp_dir: dir} do
    slower = %{same(2) | ms: [1200, 1200, 1200]}

    assert {:error, message, report} =
             run(dir, %{base: %{same(1) | ms: [1000, 5000, 1000]}, tip: slower})

    assert message =~ @file_path
    assert message =~ "slower"
    assert message =~ "1000"
    assert message =~ "1200"

    assert report.total.base.lines == 8
    assert report.total.tip.lines == 13
    assert report.total.base.tests == 1
    assert report.total.tip.tests == 2
    assert report.total.base.assertions == 2
    assert report.total.tip.assertions == 3
    assert File.read!(Path.join(dir, "migration.report")) =~ @file_path
  end

  @tag scenario: "testing/FR-1623/S2"
  test "a tip whose moved test fails in one of three runs fails naming it", %{tmp_dir: dir} do
    flaky = %{same(1) | failed: [false, true, false]}

    assert {:error, message, _report} = run(dir, %{base: same(1), tip: flaky})

    assert message =~ @file_path
    assert message =~ "failed 1 of 3 runs"
  end

  @tag scenario: "testing/FR-1623/S2"
  test "a tip that lets one more mutant survive fails naming it", %{tmp_dir: dir} do
    assert {:error, message, _report} = run(dir, %{base: same(1), tip: same(1)}, {2, 3})

    assert message =~ @file_path
    assert message =~ "1 more surviving mutant"
  end

  test "a tip no worse is green and written as green", %{tmp_dir: dir} do
    assert {:ok, report} = run(dir, %{base: same(1), tip: same(1)}, {2, 2})

    assert report.green?
    assert File.read!(Path.join(dir, "migration.report")) =~ "result: green"
  end
end
