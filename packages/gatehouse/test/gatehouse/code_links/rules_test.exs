defmodule Gatehouse.CodeLinks.RulesTest do
  @moduledoc "`testing/FR-12207`: a rule names its fixture and its miss, and widens no package by more than 5 %."
  # protects: testing/FR-12207, a rule nobody can check widens every selection
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks.Rules
  alias Gatehouse.Config
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.ReachReport
  alias Mix.Tasks.Gatehouse.Reach, as: ReachTask

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-12207/S1"
  test "testing/FR-12207/S1 a rule with no fixture and one with no miss are named with what they lack" do
    whole = %{
      name: :whole,
      source: :source,
      fixture: {"a_test.exs", "a"},
      miss: {"b_test.exs", "B"}
    }

    moved = whole |> Map.delete(:miss) |> Map.merge(%{name: :moved, moved: "a reader"})
    no_fixture = whole |> Map.delete(:fixture) |> Map.put(:name, :no_fixture)
    no_miss = %{Map.delete(whole, :miss) | name: :no_miss}

    assert Rules.lacking([whole, no_fixture, moved, no_miss]) ==
             [no_fixture: :fixture, no_miss: :miss]
  end

  test "each rule of the graph has its fixture and its miss" do
    assert Rules.lacking(Rules.all()) == []

    for %{name: rule, fixture: {file, test}} <- Rules.all() do
      text = "../../.." |> Path.join(file) |> Path.expand(__DIR__) |> File.read!()
      assert {rule, text =~ ~s|test "#{test}"|} == {rule, true}
    end
  end

  # {the case, tests selected per changed file at the base, in the tree, the packages named}
  @means [
    {"as wide as the base", %{"packages/a" => 100}, %{"packages/a" => 100}, []},
    {"5 % wider", %{"packages/a" => 100}, %{"packages/a" => 105}, []},
    {"6 % wider", %{"packages/a" => 100}, %{"packages/a" => 106}, ["packages/a"]},
    {"one wider and one narrower", %{"packages/a" => 100, "packages/b" => 100},
     %{"packages/a" => 106, "packages/b" => 50}, ["packages/a"]},
    {"a package the base lacks", %{}, %{"packages/a" => 106}, []}
  ]

  @tag scenario: "testing/FR-12207/S2"
  test "testing/FR-12207/S2 a package whose mean rises by more than 5 % is named" do
    figures = &Map.new(&1, fn {package, mean} -> {package, {mean, mean}} end)

    for {kind, base, tree, named} <- @means do
      assert {kind, ReachReport.wider(figures.(base), figures.(tree))} == {kind, named}
    end
  end

  test "the figures printed at the base are read again" do
    figures = %{"packages/a" => {100.25, 7}, "." => {0.0, 0}}

    assert figures |> ReachReport.selected_lines() |> Enum.join("\n") |> ReachReport.read() ==
             figures
  end

  @tag scenario: "testing/FR-12207/S2"
  test "`--stats --base` exits non-zero for a package wider than at the base", %{tmp_dir: root} do
    module = &"defmodule #{&1} do\n  def run, do: #{&2}\nend\n"

    GitFixture.repo!(root, %{
      ".gatehouse.exs" =>
        ~S|[tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], store: "fx-passes"]]|,
      "lib/a.ex" => module.("A", ":ok"),
      "lib/b.ex" => module.("B", ":ok"),
      "test/a_test.exs" => module.("ATest", "A.run()"),
      "test/two_test.exs" => module.("TwoTest", "{A.run(), B.run()}")
    })

    assert run(root, "mean 1.50, median 1") == [
             "tests per changed library file, .: mean 1.50, median 1",
             "at the base, .: mean 1.50, median 1"
           ]

    assert_raise Mix.Error, ~r/5 %.*: \.$/, fn -> run(root, "mean 1.40, median 1") end

    assert_raise Mix.Error, ~r/main prints no tests per changed library file/, fn ->
      run(root, nil)
    end

    refute GitFixture.git!(root, ["worktree", "list"]) =~ "reach-base"
  end

  # The lines of `--stats --base main` when the base's own run prints `figures`.
  defp run(root, figures) do
    line = if figures, do: "tests per changed library file, .: #{figures}", else: "no figures"
    mix = Path.join(root, ".git/mix")
    File.write!(mix, "#!/bin/sh\ntest \"$*\" = 'gatehouse.reach --stats' && echo '#{line}'\n")
    File.chmod!(mix, 0o755)

    Config.with_scoped(:mix, mix, fn ->
      Config.with_scoped(:root, root, fn -> ReachTask.run(["--stats", "--base", "main"]) end)
    end)

    for line <- printed(), line =~ ~r/median/, do: line
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end
end
