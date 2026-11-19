# protects: testing/FR-1102/S1 S2 S3 S4 S5 - each slow file's median and each tier's total are rows of a keyed time.ceiling that only falls
defmodule Gatehouse.Tests.TimeCeilingTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping
  alias Gatehouse.Bookkeeping.Raises
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.{Speed, Store, TimeCeiling}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "make-tests-fast-by-construction"

  defp put(dir, name, text) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, name), text)
  end

  defp read(dir), do: File.read!(Path.join(dir, "time.ceiling"))

  @tag scenario: "testing/FR-1102/S1"
  test "the seed adds a row for a file over two seconds and none for one under", %{
    tmp_dir: dir
  } do
    medians = %{"test/foo_test.exs" => 4_100, "test/quick_test.exs" => 1_900}

    assert {:ok, ["median:test/foo_test.exs"]} = TimeCeiling.seed(dir, medians, @change)
    text = read(dir)

    assert text =~ ~r/^median:test\/foo_test\.exs 4100 # change: #{@change}$/m
    refute text =~ "quick_test"
    assert TimeCeiling.rows(dir) == %{"median:test/foo_test.exs" => 4_100}

    assert {:ok, []} =
             TimeCeiling.seed(dir, Map.put(medians, "test/foo_test.exs", 9_000), @change)

    assert TimeCeiling.rows(dir) == %{"median:test/foo_test.exs" => 4_100}
  end

  @tag scenario: "testing/FR-1102/S1"
  test "mix gatehouse.time --seed reads the store's medians per suite", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    store = Path.join(dir, "store")
    put(Path.join(root, "packages/foo"), "test.ceiling", "sync 0\n")

    for ms <- [4_000, 4_100, 4_200],
        do: Store.record_duration(store, "packages/foo/test/foo_test.exs", :plain, ms)

    Store.record_duration(store, "packages/foo/test/quick_test.exs", :plain, 300)
    Store.record_duration(store, "packages/bar/test/bar_test.exs", :plain, 9_000)

    Mix.Tasks.Gatehouse.Time.run(["--seed", "--root", root, "--store", store])

    assert TimeCeiling.rows(Path.join(root, "packages/foo")) == %{
             "median:test/foo_test.exs" => 4_100
           }

    assert read(Path.join(root, "packages/foo")) =~ "# change: #{@change}"
    refute File.exists?(Path.join(root, "packages/bar/time.ceiling"))
  end

  test "the seed writes the default tier's wall from test.ceiling, which stays its source", %{
    tmp_dir: dir
  } do
    put(dir, "test.ceiling", "wall 90\nsync 3\n")

    assert {:ok, ["wall:default"]} = TimeCeiling.seed(dir, %{}, @change)
    assert TimeCeiling.rows(dir) == %{"wall:default" => 90}
    assert TimeCeiling.disagreements(dir) == []

    put(dir, "test.ceiling", "wall 80\nsync 3\n")
    assert [message] = TimeCeiling.disagreements(dir)
    assert message =~ "wall:default 90" and message =~ "wall 80"
    assert {:ok, 80} = Speed.budget(dir)
  end

  @tag scenario: "testing/FR-1102/S2"
  test "a file with no row has the two-second budget, a file with a row has its row", %{
    tmp_dir: dir
  } do
    put(dir, "time.ceiling", "median:test/slow_test.exs 4100 # change: #{@change}\n")

    assert Speed.file_budget(dir, "test/new_test.exs") == 2_000
    assert Speed.file_budget(dir, "test/slow_test.exs") == 4_100

    rows = [
      %{file: "test/new_test.exs", ms: 2_600, slow: nil},
      %{file: "test/slow_test.exs", ms: 4_000, slow: nil}
    ]

    assert [%{file: "test/new_test.exs", detail: detail}] =
             Speed.speed(rows, budget_s: 100, wall_s: 10, medians: TimeCeiling.medians(dir))

    assert detail =~ "2.6 s" and detail =~ "2.0 s"
  end

  @tag scenario: "testing/FR-1102/S3"
  test "a raised median row with no change tail fails the bookkeeping check", %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => """
      [bookkeeping: [ratchets: [{["**/*.ceiling"], owner: "@ana", ratchet: :down}]]]
      """,
      "packages/foo/time.ceiling" => "median:test/foo_test.exs 4100 # change: #{@change}\n"
    })

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(dir, "packages/foo/time.ceiling", "median:test/foo_test.exs 5000\n")
    GitFixture.commit!(dir, "raise the row")

    assert Bookkeeping.kind("packages/foo/time.ceiling", Bookkeeping.settings(dir)) == :keyed
    assert [finding] = Raises.findings(dir)
    assert finding.file == "packages/foo/time.ceiling"
    assert finding.message =~ "`median:test/foo_test.exs` rose from 4100 to 5000"

    GitFixture.put!(
      dir,
      "packages/foo/time.ceiling",
      "median:test/foo_test.exs 5000 # change: some-change\n"
    )

    assert Raises.findings(dir) == []
  end

  @tag scenario: "testing/FR-1102/S4"
  test "write lowers a row whose median fell by a tenth and never raises one", %{tmp_dir: dir} do
    put(
      dir,
      "time.ceiling",
      "# slow files\nmedian:test/a_test.exs 4100 # change: #{@change}\nmedian:test/b_test.exs 4100\n"
    )

    medians = %{"test/a_test.exs" => 3_000, "test/b_test.exs" => 4_000}
    assert {:ok, ["median:test/a_test.exs"]} = TimeCeiling.write(dir, medians)

    assert TimeCeiling.rows(dir) == %{
             "median:test/a_test.exs" => 3_000,
             "median:test/b_test.exs" => 4_100
           }

    assert read(dir) =~ "# slow files\n"

    assert {:ok, []} = TimeCeiling.write(dir, %{"test/a_test.exs" => 9_000})
    assert TimeCeiling.rows(dir)["median:test/a_test.exs"] == 3_000
  end

  @tag scenario: "testing/FR-1102/S5"
  test "a tier's total is compared with its wall row and a fifth over it is allowed", %{
    tmp_dir: dir
  } do
    put(dir, "time.ceiling", "wall:integration_docker 600 # change: #{@change}\n")

    assert {:ok, 600} = Speed.budget(dir, "integration_docker")
    assert :error = Speed.budget(dir, "playwright")

    rows = [%{file: "test/container_test.exs", ms: 1_000, slow: nil}]
    {:ok, budget} = Speed.budget(dir, "integration_docker")
    assert Speed.speed(rows, budget_s: budget, wall_s: 650) == []
    assert [%{file: nil, detail: detail}] = Speed.speed(rows, budget_s: budget, wall_s: 730)
    assert detail =~ "600 s budget"
  end

  test "two sides that both lower a time row merge to the lower, not to a sum" do
    settings = Bookkeeping.build([])
    assert Bookkeeping.kind("packages/foo/time.ceiling", settings) == :keyed

    base = "median:test/a_test.exs 4100\nwall:default 90\n"
    ours = "median:test/a_test.exs 3000\nwall:default 80\n"
    theirs = "median:test/a_test.exs 3500\nwall:default 85\n"

    assert {:ok, merged} =
             Bookkeeping.merge("packages/foo/time.ceiling", base, ours, theirs, 7, settings)

    assert merged =~ "median:test/a_test.exs 3000"
    assert merged =~ "wall:default 80"
  end
end
