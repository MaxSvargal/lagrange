defmodule Gatehouse.OpenSpec.LandTrainMigrationReportTest do
  @moduledoc """
  A change with `migration: tests` rides a train only when its last commit names, in a
  `Migration-Report:` trailer, the hash of a green report of its tip tree (`testing/FR-1623`).
  The report is the change's `migration.report`, committed in a last commit of its own, so the
  tree it names is the parent of that commit.
  """
  # protects: testing/FR-1623 - a migration change lands only with a green report of its tip tree attached
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land.Train
  alias Gatehouse.Tests.MigrationReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, dir: dir, main: main}
  end

  defp tree(main, rev) do
    {out, 0} = System.cmd("git", ["rev-parse", rev <> "^{tree}"], cd: main)
    String.trim(out)
  end

  # A branch of a `migration: tests` change; `report` is `:none`, `:green`, `:red` or `:stale`.
  defp lane(main, name, report) do
    git(main, ["checkout", "-q", "-b", "lane/" <> name, "main"])
    put(main, "openspec/changes/#{name}/.openspec.yaml", "status: approved\nmigration: tests\n")
    put(main, "test/#{name}_test.exs", "# #{name}\n")
    commit(main, "Migrate #{name}")

    if report != :none do
      measured = if report == :stale, do: "0000000000", else: tree(main, "HEAD")
      result = if report == :red, do: "red", else: "green"
      text = "base: main\ntip-tree: #{measured}\nresult: #{result}\n"
      put(main, "openspec/changes/#{name}/migration.report", text)
      commit(main, "Attach the report\n\nMigration-Report: #{MigrationReport.hash(text)}")
    end

    {head, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: main)
    git(main, ["checkout", "-q", "main"])
    %{"branch" => "lane/" <> name, "head" => String.trim(head)}
  end

  defp form(main, dir, entries),
    do: Train.form(main, entries, base: "main", name: "t", dir: Path.join(dir, "trains"))

  @tag scenario: "testing/FR-1623/S3"
  test "a migration change with no report is held naming it, one with a green report lands",
       %{main: main, dir: dir} do
    bare = lane(main, "bare", :none)
    reported = lane(main, "reported", :green)

    {:ok, train} = form(main, dir, [bare, reported])

    assert Enum.map(train.merged, & &1["branch"]) == ["lane/reported"]
    assert [%{entry: %{"branch" => "lane/bare"}, reason: reason}] = train.held
    assert reason =~ "Migration-Report"
    assert reason =~ "bare"
  end

  @tag scenario: "testing/FR-1623/S3"
  test "a trailer that names a red report, or a report of another tree, holds the change",
       %{main: main, dir: dir} do
    red = lane(main, "red", :red)
    stale = lane(main, "stale", :stale)

    {:ok, train} = form(main, dir, [red, stale])

    assert train.merged == []
    assert [%{reason: red_reason}, %{reason: stale_reason}] = train.held
    assert red_reason =~ "red"
    assert stale_reason =~ "tip tree"
  end

  test "a change that does not say migration: tests needs no report", %{main: main, dir: dir} do
    git(main, ["checkout", "-q", "-b", "lane/plain", "main"])
    put(main, "openspec/changes/plain/.openspec.yaml", "status: approved\n")
    commit(main, "Plain change")
    {head, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: main)
    git(main, ["checkout", "-q", "main"])

    {:ok, train} = form(main, dir, [%{"branch" => "lane/plain", "head" => String.trim(head)}])

    assert Enum.map(train.merged, & &1["branch"]) == ["lane/plain"]
    assert train.held == []
  end
end
