defmodule Mix.Tasks.Gatehouse.DebtTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp tree(root, budget, rows) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [debt: [ledger: "debt.tsv", budget: budget]]
      )
    )

    put(root, "debt.tsv", Enum.map_join(rows, "", &(Enum.join(&1, "\t") <> "\n")))
    commit(root, "tree")
    Gatehouse.Config.put_scoped(:root, root)
  end

  defp debt(args), do: capture_io(fn -> Mix.Tasks.Gatehouse.Debt.run(args) end)

  defp draft(root), do: Path.join(root, "openspec/changes/pay-the-debt-due-#{Date.utc_today()}")

  defp totals(root) do
    for %{"kind" => "debt_total"} = event <- Gatehouse.Events.read(root, with_test: true),
        do: event
  end

  @tag scenario: "testing/FR-1441/S1"
  test "over the budget the draft pays the costliest entry", %{tmp_dir: root} do
    tree(root, 2, [
      ["big", "lib/a.ex", "todos", "5"],
      ["small", "lib/b.ex", "todos", "1"],
      ["mid", "lib/c.ex", "todos", "3"]
    ])

    out = debt(["due", "--write"])

    assert out =~ "big"
    assert File.read!(Path.join(draft(root), ".openspec.yaml")) =~ "priority: 0"
    assert File.read!(Path.join(draft(root), ".openspec.yaml")) =~ "status: draft"
    tasks = File.read!(Path.join(draft(root), "tasks.md"))
    assert [task] = Regex.scan(~r/^- \[ \] .*$/m, tasks)
    assert hd(task) =~ "lib/a.ex"
    refute tasks =~ "lib/c.ex"
  end

  @tag scenario: "testing/FR-1441/S2"
  test "two runs leave one total for the day", %{tmp_dir: root} do
    tree(root, nil, [["big", "lib/a.ex", "todos", "5"]])

    assert totals(root) == []
    first = debt([])
    debt([])

    assert [total] = totals(root)
    assert total["data"]["count"] == 1
    assert total["data"]["cost"] == %{"todos" => 5}
    assert first =~ "1 entries"
    assert first =~ "budget: 1, none set"
  end

  @tag scenario: "testing/FR-1441/S3"
  test "expired entries and an overrun list as due and exit 0", %{tmp_dir: root} do
    tree(root, 1, [
      ["old", "lib/a.ex", "todos", "1", "2020-01-01", "@owner"],
      ["big", "lib/b.ex", "todos", "5"],
      ["mid", "lib/c.ex", "todos", "3"]
    ])

    report = debt([])
    assert report =~ "budget: 3 of 1"
    assert report =~ "expired"
    assert report =~ "lib/a.ex"

    due = debt(["due"])
    assert due =~ "lib/a.ex"
    assert due =~ "lib/b.ex"
    refute due =~ "lib/c.ex"
    refute File.exists?(draft(root))
  end

  test "--json writes no total and an empty due list writes no draft", %{tmp_dir: root} do
    tree(root, nil, [["big", "lib/a.ex", "todos", "5"]])

    json = JSON.decode!(debt(["--json"]))
    assert json["count"] == 1
    assert totals(root) == []

    debt(["due", "--write"])
    refute File.exists?(draft(root))
  end
end
