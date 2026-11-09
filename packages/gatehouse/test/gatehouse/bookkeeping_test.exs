defmodule Gatehouse.BookkeepingTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping

  @section [
    kinds: [
      register: ["baselines/stages.tsv"],
      surface: ["**/surface.ceiling"],
      prose: ["**/prose.ceiling"],
      keyed: ["**/test.ceiling"],
      scalar: ["**/*.ceiling"],
      baseline: ["baselines/*.tsv"],
      ledger: ["promoted.tsv"],
      lock: ["obligations.lock"],
      package_surface: ["pkg/surface.baseline"]
    ],
    hints: %{
      "graph.tsv" => "mix graph --write-baseline",
      "obligations.lock" => "mix lock --write"
    }
  ]

  @surface "web/surface.ceiling"
  @graph "baselines/graph.tsv"

  @surface_base """
  # cap lines=285 comments=60 socket=0 attrs=0
  lib/a.ex 400 70 0 0
  lib/b.ex 500 80 0 0
  lib/c.ex 600 90 0 0
  """

  @graph_base """
  # Domain graph baseline.
  Build\tEngine\t146
  Design\tEngine\t162
  Design\tRepo\t5
  """

  setup do
    %{settings: Bookkeeping.build(@section)}
  end

  defp edit(text, from, to) do
    assert String.contains?(text, from)
    String.replace(text, from, to)
  end

  defp markers(text),
    do: Enum.count(String.split(text, "\n"), &String.starts_with?(&1, "<<<<<<<"))

  test "a path's kind is its first matching glob", %{settings: s} do
    assert Bookkeeping.kind("baselines/stages.tsv", s) == :register
    assert Bookkeeping.kind("baselines/graph.tsv", s) == :baseline
    assert Bookkeeping.kind("surface.ceiling", s) == :surface
    assert Bookkeeping.kind("a/b/test.ceiling", s) == :keyed
    assert Bookkeeping.kind("a/bytes.ceiling", s) == :scalar
    assert Bookkeeping.kind("lib/a.ex", s) == nil
    assert Bookkeeping.ceiling?("a/prose.ceiling", s)
    refute Bookkeeping.ceiling?(@graph, s)
    assert ":(glob)**/*.ceiling" in Bookkeeping.pathspecs(s)
  end

  test "with no section, test.ceiling is keyed and any other ceiling a scalar" do
    s = Bookkeeping.build([])
    assert Bookkeeping.kind("test.ceiling", s) == :keyed
    assert Bookkeeping.kind("apps/x/bytes.ceiling", s) == :scalar
    assert Bookkeeping.kind("x.tsv", s) == nil
  end

  test "raises of two different rows both land", %{settings: s} do
    ours = edit(@surface_base, "lib/a.ex 400 70", "lib/a.ex 420 70")
    theirs = edit(@surface_base, "lib/b.ex 500 80", "lib/b.ex 500 95")

    assert {:ok, text} = Bookkeeping.merge(@surface, @surface_base, ours, theirs, 7, s)
    assert text =~ "lib/a.ex 420 70 0 0\n"
    assert text =~ "lib/b.ex 500 95 0 0\n"
    assert markers(text) == 0
  end

  test "a row added on one side and one removed on the other", %{settings: s} do
    ours = @surface_base <> "lib/d.ex 700 10 0 0\n"
    theirs = edit(@surface_base, "lib/c.ex 600 90 0 0\n", "")

    assert {:ok, text} = Bookkeeping.merge(@surface, @surface_base, ours, theirs, 7, s)
    assert text =~ "lib/d.ex 700 10 0 0"
    refute text =~ "lib/c.ex"
  end

  test "comment lines changed on both sides keep both", %{settings: s} do
    ours = edit(@surface_base, "# cap", "# ours explains a raise\n# cap")
    theirs = edit(@surface_base, "# cap", "# theirs explains another\n# cap")

    assert {:ok, text} = Bookkeeping.merge(@surface, @surface_base, ours, theirs, 7, s)
    assert text =~ "# ours explains a raise\n"
    assert text =~ "# theirs explains another\n"
    assert markers(text) == 0
  end

  test "both sides change one ceiling row: the lower of each field", %{settings: s} do
    ours = edit(@surface_base, "lib/b.ex 500 80 0 0", "lib/b.ex 520 70 0 1")
    theirs = edit(@surface_base, "lib/b.ex 500 80 0 0", "lib/b.ex 480 85 0 0")

    assert {:ok, text} = Bookkeeping.merge(@surface, @surface_base, ours, theirs, 7, s)
    assert text =~ "lib/b.ex 480 70 0 0\n"
    assert markers(text) == 0
  end

  test "an unsorted prose ceiling keeps its order and lowers", %{settings: s} do
    path = "app/prose.ceiling"
    base = "prose|lib|20.0\nblock|lib/z.ex|Z\nhits|label|4\n"
    ours = "prose|lib|19.0\nblock|lib/z.ex|Z\nblock|lib/y.ex|Y\nhits|label|4\n"
    theirs = "prose|lib|19.5\nblock|lib/z.ex|Z\nhits|label|3\n"

    assert {:ok, text} = Bookkeeping.merge(path, base, ours, theirs, 7, s)
    assert text == "prose|lib|19.0\nblock|lib/z.ex|Z\nblock|lib/y.ex|Y\nhits|label|3\n"
  end

  test "both sides change one baseline row: that row alone conflicts, with its hint", %{
    settings: s
  } do
    ours =
      @graph_base
      |> edit("Design\tEngine\t162", "Design\tEngine\t170")
      |> edit("Build\tEngine\t146", "Build\tEngine\t140")

    theirs = edit(@graph_base, "Design\tEngine\t162", "Design\tEngine\t165")

    assert {:conflict, text} = Bookkeeping.merge(@graph, @graph_base, ours, theirs, 7, s)
    assert markers(text) == 1
    assert text =~ "Build\tEngine\t140\n"
    assert text =~ "Design\tRepo\t5\n"

    assert text =~
             "<<<<<<< ours\nDesign\tEngine\t170\n=======\nDesign\tEngine\t165\n>>>>>>> theirs; re-measure: mix graph --write-baseline\n"
  end

  test "both sides change one dslerror row: that row alone conflicts", %{settings: s} do
    base = "unused Pkg.a/0\ndslerror lib/a.ex 2\nenv lib/b.ex 1\n"
    ours = edit(base, "dslerror lib/a.ex 2", "dslerror lib/a.ex 1")
    theirs = edit(base, "dslerror lib/a.ex 2", "dslerror lib/a.ex 3")

    assert {:conflict, text} = Bookkeeping.merge("pkg/surface.baseline", base, ours, theirs, 7, s)
    assert markers(text) == 1
    assert text =~ "<<<<<<< ours\ndslerror lib/a.ex 1\n=======\ndslerror lib/a.ex 3\n"
  end

  @ledger "promoted.tsv"
  @ledger_base "# change\ttest\tlive\na\tcontract/x_test.exs\ttest/x_test.exs\n"

  test "two branches that each add a ledger row merge to both rows", %{settings: s} do
    ours = @ledger_base <> "a\tcontract/y_test.exs\ttest/b_test.exs\n"
    theirs = @ledger_base <> "a\tcontract/z_test.exs\ttest/c_test.exs\n"

    assert {:ok, text} = Bookkeeping.merge(@ledger, @ledger_base, ours, theirs, 7, s)

    assert text ==
             @ledger_base <>
               "a\tcontract/y_test.exs\ttest/b_test.exs\na\tcontract/z_test.exs\ttest/c_test.exs\n"
  end

  test "two branches that repoint one ledger row conflict on that row", %{settings: s} do
    base = @ledger_base <> "a\tcontract/y_test.exs\ttest/y_test.exs\n"

    ours =
      edit(
        base,
        "a\tcontract/x_test.exs\ttest/x_test.exs",
        "a\tcontract/x_test.exs\tours_test.exs"
      )

    theirs =
      edit(
        base,
        "a\tcontract/x_test.exs\ttest/x_test.exs",
        "a\tcontract/x_test.exs\ttheirs_test.exs"
      )

    assert {:conflict, text} = Bookkeeping.merge(@ledger, base, ours, theirs, 7, s)
    assert markers(text) == 1
    assert text =~ "a\tcontract/y_test.exs\ttest/y_test.exs\n"

    assert text =~
             "<<<<<<< ours\na\tcontract/x_test.exs\tours_test.exs\n=======\na\tcontract/x_test.exs\ttheirs_test.exs\n>>>>>>>"
  end

  @lock "obligations.lock"
  @lock_base "# rows\nbilling/FR-009\taaaa\n\tbilling/FR-009/S1\tbbbb\nbilling/FR-011\tcccc\n\tbilling/FR-011/S1\tdddd\n"

  @tag scenario: "verification/FR-050/S5"
  test "neighbouring lock rows merge cleanly and one id changed twice conflicts alone",
       %{settings: s} do
    added = "billing/FR-010\teeee\n\tbilling/FR-010/S1\tffff\n"
    ours = edit(@lock_base, "billing/FR-011\tcccc\n", added <> "billing/FR-011\tcccc\n")
    theirs = edit(@lock_base, "billing/FR-011\tcccc", "billing/FR-011\t1111")

    assert {:ok, text} = Bookkeeping.merge(@lock, @lock_base, ours, theirs, 7, s)
    assert text == edit(ours, "billing/FR-011\tcccc", "billing/FR-011\t1111")

    other = edit(@lock_base, "billing/FR-011\tcccc", "billing/FR-011\t3333")
    assert {:conflict, text} = Bookkeeping.merge(@lock, @lock_base, theirs, other, 7, s)
    assert markers(text) == 1
    assert text =~ "re-measure: mix lock --write"
  end

  test "parse and render round-trip byte for byte", %{settings: s} do
    for {path, text} <- [{@surface, @surface_base}, {@graph, @graph_base}] do
      assert Bookkeeping.render(Bookkeeping.parse(path, text, s)) == text
      assert {:ok, ^text} = Bookkeeping.merge(path, text, text, text, 7, s)
    end
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the driver under plain elixir reads the project's kinds and writes markers over ours",
       %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[bookkeeping: #{inspect(@section)}]")

    files =
      for {name, text} <- [
            base: @graph_base,
            ours: edit(@graph_base, "Design\tRepo\t5", "Design\tRepo\t7"),
            theirs: edit(@graph_base, "Design\tRepo\t5", "Design\tRepo\t6")
          ] do
        path = Path.join(dir, Atom.to_string(name))
        File.write!(path, text)
        path
      end

    driver = "Gatehouse.Bookkeeping.CLI.main(System.argv())"
    args = ["-pa", Mix.Project.compile_path(), "-e", driver, "--"] ++ files ++ [@graph, "7"]
    {_, status} = System.cmd("elixir", args, cd: dir)

    assert status == 1
    merged = File.read!(Enum.at(files, 1))
    assert markers(merged) == 1
    assert merged =~ "re-measure: mix graph --write-baseline"
  end

  @tag subject: "testing/FR-930/S3"
  test "a lowered limit keeps its headroom and is never raised" do
    row = Bookkeeping.row(:keyed, "lines 1000")

    assert Bookkeeping.lower_line(:keyed, row, 800, 80) == "lines 880"
    assert Bookkeeping.lower_line(:keyed, row, 950, 80) == "lines 1000"
  end
end
