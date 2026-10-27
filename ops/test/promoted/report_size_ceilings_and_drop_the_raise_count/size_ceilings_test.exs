defmodule Axonn.Promoted.ReportSizeCeilingsAndDropTheRaiseCount.SizeCeilingsTest do
  @moduledoc "Promoted out of the archived change report-size-ceilings-and-drop-the-raise-count."
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  defp app(dir, ceiling, files) do
    File.mkdir_p!(Path.join(dir, "test/support"))
    File.write!(Path.join(dir, "test.ceiling"), ceiling)
    for {path, text} <- files, do: File.write!(Path.join(dir, path), text)
    dir
  end

  defp details(findings), do: Enum.map_join(findings, "\n", & &1.detail)

  describe "an app's counts over their rows are reported" do
    @describetag subject: "testing/FR-059/an-app-s-counts-over-their-rows-are-reported"
    @describetag :tmp_dir

    test "slow and support_lines over their rows split off as reported", %{tmp_dir: dir} do
      app(dir, "slow 0\nsupport_lines 1\n", %{
        "test/a_test.exs" => ~s|defmodule ATest do\n  @moduletag slow: "boots a node"\nend\n|,
        "test/support/helper.ex" => "a\nb\nc\n"
      })

      assert {:over, findings} = apply(Ops.ProductTests, :check, [dir])
      assert {[], reported} = apply(Gatehouse.Tests.SuiteChecks, :split, [findings])
      assert details(reported) =~ "slow 1 > 0"
      assert details(reported) =~ "support_lines 3 > 1"
    end
  end

  describe "a package's counts over their rows are reported" do
    @describetag subject: "testing/FR-059/a-package-s-counts-over-their-rows-are"
    @describetag :tmp_dir

    test "lines over their row split off as reported", %{tmp_dir: dir} do
      app(dir, "lines 1\nsync 0\n", %{"test/a_test.exs" => "a\nb\nc\n"})

      counts = apply(Gatehouse.Tests.SuiteChecks, :counts, [dir])
      findings = apply(Gatehouse.Tests.SuiteChecks, :over, [dir, counts])

      assert {[], reported} = apply(Gatehouse.Tests.SuiteChecks, :split, [findings])
      assert details(reported) =~ "lines 3 > 1"
    end

    @tag subject:
           "testing/FR-059/a-package-s-counts-over-their-rows-are/sync-counts-test-s-own-case"
    test "sync counts a test's own case, not a heredoc or a support script", %{tmp_dir: dir} do
      app(dir, "lines 100\nsync 1\n", %{
        "test/a_test.exs" => "defmodule ATest do\n  use ExUnit.Case, async: false\nend\n",
        "test/b_test.exs" =>
          ~s|defmodule BTest do\n  use ExUnit.Case, async: true\n\n  @app """\n  defmodule App.CTest do\n    use App.DataCase, async: false\n  end\n  """\nend\n|,
        "test/support/world.exs" => "defmodule World do\n  use ExUnit.Case, async: false\nend\n"
      })

      assert %{"sync" => 1} = apply(Gatehouse.Tests.SuiteChecks, :counts, [dir])
    end
  end

  describe "a rule still fails" do
    @describetag subject: "testing/FR-059/a-rule-still-fails"

    test "an uncited rule is an error and an overfull unenforced count is only a note" do
      docs = [{"docs/agents/x.md", "A migration must never drop a column in place.\n"}]

      assert {:error, [line]} = apply(Gatehouse.DocRules, :check, [docs, fn _ -> true end])
      assert line =~ "docs/agents/x.md:1:"

      assert apply(Gatehouse.DocRules, :ceiling_note, [5, 3]) =~
               "5 `(unenforced)` rules, over the 3"

      assert apply(Gatehouse.DocRules, :ceiling_note, [3, 3]) == nil
    end
  end

  describe "a domain edge over its baseline is reported" do
    @describetag subject: "testing/FR-059/a-domain-edge-over-its-baseline-is-reported"

    test "the verdict is ok and says so" do
      baseline = %{{"Accounts", "Repo"} => 1}
      measured = %{{"Accounts", "Repo"} => 2}

      assert {:ok, report} = apply(Ops.DomainGraph, :verdict, [baseline, measured])
      assert report =~ "reported, not failing"
      assert report =~ "Lagrange.Accounts -> Axonn.Repo"
    end
  end

  describe "a raised value needs no reason" do
    @describetag subject: "testing/FR-059/a-raised-value-needs-no-reason"

    test "no raise machinery and no raise check remain" do
      for fun <- [:raises, :diff_raises, :unexplained, :explained?, :staged, :branch] do
        refute function_exported?(Gatehouse.Bookkeeping, fun, 1) or
                 function_exported?(Gatehouse.Bookkeeping, fun, 2) or
                 function_exported?(Gatehouse.Bookkeeping, fun, 3)
      end

      names = Enum.map(apply(Ops.Gates, :list, [:openspec_check]), & &1.name)

      refute "ratchet raises explained" in names
      refute "ratchet raise counts" in names
      refute File.exists?(Path.join(@root, "ops/baselines/ratchet_raises.tsv"))
      refute File.exists?(Path.join(@root, "ops/scripts/ratchet_raises.exs"))
    end
  end

  describe "the agent docs keep their rule count as a report" do
    @describetag subject: "verification/FR-056/the-agent-docs-keep-their-rule-count-as-a"

    test "a count that differs comes back as a line naming both numbers" do
      docs = apply(Gatehouse.DocRules, :docs, [])
      recorded = apply(Gatehouse.DocRules, :recorded_count, [])

      assert apply(Gatehouse.DocRules, :guard, [docs, recorded]) == []
      assert [line] = apply(Gatehouse.DocRules, :guard, [docs, recorded + 1])
      assert line =~ "#{recorded} rules counted, #{recorded + 1} recorded"
    end
  end

  describe "a doc over its byte row is reported" do
    @describetag subject: "verification/FR-056/a-doc-over-its-byte-row-is-reported"

    test "the note names the file, its size and its row" do
      docs = apply(Gatehouse.DocRules, :docs, [])
      {path, text} = List.first(docs)
      ceilings = docs |> Map.new(fn {p, t} -> {p, byte_size(t)} end) |> Map.put(path, 1)

      [note] = apply(Gatehouse.DocRules, :byte_notes, [docs, ceilings])
      assert note =~ "#{path}: #{byte_size(text)} bytes, over its row of 1"
    end
  end

  describe "a new doc is reported" do
    @describetag subject: "verification/FR-056/a-new-doc-is-reported"

    test "a doc with no row is named in the notes" do
      docs = [{"docs/agents/new-topic.md", "# New topic\n"}]
      [note] = apply(Gatehouse.DocRules, :byte_notes, [docs, %{}])
      assert note =~ "docs/agents/new-topic.md: 12 bytes and no row"
    end
  end
end
