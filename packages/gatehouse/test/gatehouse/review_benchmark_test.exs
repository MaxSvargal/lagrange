defmodule Gatehouse.ReviewBenchmarkTest do
  @moduledoc "`verification/FR-909`: the reviewer is measured against known defects."
  use ExUnit.Case, async: true

  alias Gatehouse.Review.{Benchmark, Finding}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @defect %{kind: :defect, commit: "aaaa1111", file: "lib/a.ex", lines: [3..3]}
  @clean %{kind: :clean, commit: "bbbb2222", file: "lib/a.ex", lines: []}

  defp finding(source, line) do
    Finding.new!(
      source: source,
      rule: "#{source}.rule",
      file: "lib/a.ex",
      line: line,
      claim: "claim",
      failure: "failure"
    )
  end

  defp run(dir, findings_by_commit) do
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "lib/a.ex"), """
    defmodule A do
      def go(x) do
        x + 1
      end

      def other, do: 2
    end
    """)

    Benchmark.run(dir, [@defect, @clean],
      prepare: fn _root, row -> {:ok, dir, row.commit, fn -> :ok end} end,
      review: fn _dir, base -> %{findings: Map.fetch!(findings_by_commit, base)} end
    )
  end

  @tag scenario: "verification/FR-909/S1"
  test "a finding in the flagged clause counts the defect as caught by its source",
       %{tmp_dir: dir} do
    results =
      run(dir, %{
        "aaaa1111" => [finding(:mutant, 2), finding(:blast, 6)],
        "bbbb2222" => [finding(:blast, 6), finding(:blast, 2)]
      })

    assert Benchmark.catches(results) == [{"mutant", "aaaa1111", "lib/a.ex"}]

    text = Benchmark.report(results, [])
    assert text =~ "Benchmark over 1 defect(s) and 1 clean commit(s)."
    assert text =~ "| mutant | 1 of 1 | 0 on 1 clean |"
    assert text =~ "| blast | 0 of 1 | 2 on 1 clean |"
    assert text =~ "ok: no source misses"
  end

  @tag scenario: "verification/FR-909/S2"
  test "a source missing a defect the baseline caught is warned and named", %{tmp_dir: dir} do
    caught = run(dir, %{"aaaa1111" => [finding(:mutant, 3)], "bbbb2222" => []})
    path = Path.join(dir, "baseline.tsv")
    File.write!(path, Benchmark.baseline(caught))
    baseline = Benchmark.read_baseline(path)
    assert baseline == [{"mutant", "aaaa1111", "lib/a.ex"}]

    missed = run(dir, %{"aaaa1111" => [], "bbbb2222" => []})
    text = Benchmark.report(missed, baseline)

    assert text =~ "warned: a source misses a defect the baseline caught."
    assert text =~ "- mutant no longer catches aaaa1111 lib/a.ex"
  end

  test "a corpus file reads into rows with line ranges", %{tmp_dir: dir} do
    path = Path.join(dir, "corpus.tsv")

    File.write!(path, """
    kind\tcommit\tfile\tlines\twhat a reviewer should flag
    defect\taaaa1111\tlib/a.ex\t79,112-116\twrong
    clean\tbbbb2222\tlib/a.ex\t\t
    """)

    assert [%{kind: :defect, lines: [79..79, 112..116]}, %{kind: :clean, lines: []}] =
             Benchmark.read(path)
  end
end
