defmodule Gatehouse.OpenSpec.DebtTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Debt

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file [
    "defmodule ATest do",
    "  use ExUnit.Case",
    "  @tag " <> "quarantine: {\"fix-x\", ~D[2026-11-10]}",
    "  test \"flips\" do",
    "  end",
    "",
    "  # " <> "TODO tidy  debt: fix-x 2026-12-01",
    "end"
  ]
  @tasks [
    "## 2. Host",
    "",
    "- [ ] 2.1 Measure the run on the host {no-behavior: measurement}",
    "- [ ] 2.2 Wire the reader",
    "  Blocked: other-change archives first",
    "- [x] 2.3 Measured once {no-behavior: measurement}",
    "- [ ] 2.4 Plain work"
  ]

  setup %{tmp_dir: root} do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [debt: [ledger: "debt.tsv"]])
    )

    put(root, "test.ceiling", "")
    put(root, "time.ceiling", "median:test/a_test.exs 14000\nmedian:test/b_test.exs 3000\n")
    put(root, "test/a_test.exs", Enum.join(@test_file, "\n") <> "\n")
    change(root, "fix-x", %{"tasks.md" => Enum.join(@tasks, "\n") <> "\n"})
    put(root, "openspec/changes/fix-x/.openspec.yaml", "status: approved\n")
    change(root, "draft-y", %{"tasks.md" => "- [ ] 1.1 Measure {no-behavior: measurement}\n"})
    put(root, "openspec/changes/draft-y/.openspec.yaml", "status: draft\n")

    put(
      root,
      "debt.tsv",
      "# what\twhere\tmetric\tcost\texpiry\tclosing\n" <>
        "the flipping test\ttest/a_test.exs:3\tunguarded_tests\t1\t2026-11-30\tfix-x\n" <>
        "the vendored parser\tlib/parser.ex\tvendored\t2\t\t@owner\n" <>
        "a note beside the test\ttest/a_test.exs:5\ttodos\t1\n"
    )

    commit(root, "tree")
    :ok
  end

  defp origin(entries, origin), do: Enum.filter(entries, &(&1.origin == origin))

  @tag scenario: "testing/FR-1439/S1"
  test "a quarantine tag is an entry ending 14 days after its date", %{tmp_dir: root} do
    assert [entry] = origin(Debt.entries(root), "quarantine")
    assert entry.metric == "unguarded_tests"
    assert entry.cost == 1
    assert entry.expiry == ~D[2026-11-24]
    assert entry.closing == "fix-x"
    assert entry.where == "test/a_test.exs:3"
    assert entry.what == "flips"
  end

  @tag scenario: "testing/FR-1439/S2"
  test "an annotated TODO and an open measurement task are entries", %{tmp_dir: root} do
    entries = Debt.entries(root)

    assert [todo] = origin(entries, "todo")
    assert todo.expiry == ~D[2026-12-01]
    assert todo.closing == "fix-x"
    assert todo.where == "test/a_test.exs:7"
    assert todo.what == "tidy"

    assert [measurement] = origin(entries, "measurement")
    assert measurement.where == "fix-x/2.1"
    assert measurement.closing == "fix-x"
    assert measurement.metric == "open_measurements"

    assert [deferred] = origin(entries, "deferred")
    assert deferred.where == "fix-x/2.2"
    assert deferred.metric == "blocked_tasks"
  end

  @tag scenario: "testing/FR-1439/S3"
  test "a test file over the slow threshold costs its milliseconds over", %{tmp_dir: root} do
    assert [slow] = origin(Debt.entries(root), "slow_test")
    assert slow.metric == "slow_ms"
    assert slow.cost == 4000
    assert slow.where == "test/a_test.exs"
  end

  @tag scenario: "testing/FR-1439/S4"
  test "a manual row a source also yields is named its duplicate", %{tmp_dir: root} do
    entries = Debt.entries(root)
    [quarantine] = origin(entries, "quarantine")

    assert [duplicate, vendored, beside] = origin(entries, "manual")
    assert duplicate.duplicate_of == quarantine.id
    assert vendored.duplicate_of == nil
    assert beside.duplicate_of == nil
    assert vendored.cost == 2
    assert vendored.metric == "vendored"
    assert vendored.closing == "@owner"
    assert vendored.expiry == nil
  end

  test "ids are stable and unique", %{tmp_dir: root} do
    ids = Enum.map(Debt.entries(root), & &1.id)

    assert ids == Enum.map(Debt.entries(root), & &1.id)
    assert ids == Enum.uniq(ids)
    assert Enum.all?(ids, &(&1 =~ ~r/\A[0-9a-f]{12}\z/))
  end
end
