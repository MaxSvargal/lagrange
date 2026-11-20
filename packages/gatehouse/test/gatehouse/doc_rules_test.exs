# protects: verification/FR-048 FR-056 FR-1001, testing/FR-059/S3 FR-303 FR-930 - the agent docs' rules and byte rows
defmodule Gatehouse.DocRulesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{DocRules, Fixture, GitFixture}
  alias Gatehouse.DocRules.Limits

  @testing "docs/testing.md"

  setup do
    root = Fixture.write!("docs_project", "docs")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {_, 0} = System.cmd("git", ["add", "-A"], cd: root)
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  defp known(ref), do: ref in ["lint.comments", "test/a_test.exs"]

  defp with_paragraph(docs, path, paragraph) do
    List.keyreplace(
      docs,
      path,
      0,
      {path, elem(List.keyfind(docs, path, 0), 1) <> "\n" <> paragraph <> "\n"}
    )
  end

  defp last_line(docs, path),
    do: docs |> List.keyfind(path, 0) |> elem(1) |> String.split("\n") |> length()

  test "the docs are the configured globs, in order", %{root: root} do
    assert DocRules.paths(root) == ["AGENTS.md", @testing]
  end

  test "a forbidden pattern in a how-to fails, naming the file and line", %{root: root} do
    assert DocRules.forbidden(root) == []

    File.write!(Path.join(root, "docs/how-to/bad.md"), "Steps\n\n  ansible-playbook site.yml\n")

    assert DocRules.forbidden(root) == ["docs/how-to/bad.md:3: run it through mix host.*"]
  end

  test "an uncited rule fails, naming the file and line", %{root: root} do
    docs = DocRules.docs(root)
    known? = DocRules.repo_known(root)
    assert DocRules.check(docs, known?) == :ok

    added = with_paragraph(docs, @testing, "A migration must never drop a column in place.")
    line = last_line(added, @testing) - 1

    assert {:error, [problem]} = DocRules.check(added, known?)
    assert problem =~ "#{@testing}:#{line}:"
    assert problem =~ "(unenforced)"
  end

  test "a gate step, a known ref and a tracked file resolve; others dangle", %{root: root} do
    known? = DocRules.repo_known(root)
    assert known?.("format")
    assert known?.("doc_rules")
    assert known?.("lint.comments")
    assert known?.("test/a_test.exs:3")
    assert known?.("test")
    refute known?.("lint.nothing")
  end

  test "a citation of a step that does not exist fails, naming it" do
    docs = [{"docs/x.md", "Comments must earn their place. (check: lint.nothing)\n"}]

    assert {:error, [problem]} = DocRules.check(docs, &known/1)
    assert problem =~ "docs/x.md:1: `(check: lint.nothing)` names no gate step"
  end

  test "an unenforced tag over the ceiling is reported, naming the ceiling file", %{root: root} do
    docs = DocRules.docs(root)
    ceiling = DocRules.ceiling(root)
    added = with_paragraph(docs, @testing, "Never leave a job unscheduled. (unenforced)")

    assert DocRules.check(added, DocRules.repo_known(root)) == :ok
    {_problems, count} = DocRules.findings(added, DocRules.repo_known(root))
    note = DocRules.ceiling_note(count, ceiling, "docs/unenforced.ceiling")
    assert note =~ "#{ceiling + 1} `(unenforced)` rules"
    assert note =~ "docs/unenforced.ceiling"
  end

  test "only rules count: code fences, tables, headings and generated regions are not paragraphs" do
    text = """
    # Never a heading

    ```
    you must not read this
    ```

    | must | never |

    <!-- gates:start -->
    a step must run
    <!-- gates:end -->

    Plain prose with no rule word.

    - An item that must
      run across two lines. (unenforced)
    """

    assert [%{line: 15, last: 16, text: text}] = DocRules.rules(text)
    assert DocRules.citation(text) == :unenforced
  end

  @tag subject: "verification/FR-048"
  test "a rule word inside a code span does not make a rule; the same word outside it does" do
    text = """
    `pstack:principle-never-block-on-the-human` is right for reversible work.

    `mix fix` is safe here, but never on a dirty tree. (unenforced)
    """

    assert [%{line: 3}] = DocRules.rules(text)
  end

  test "a citation is the paragraph's last text; anything else is none" do
    assert DocRules.citation("Do not. (check: a, b)") == {:check, ["a", "b"]}
    assert DocRules.citation("Do not. (unenforced)") == :unenforced
    assert DocRules.citation("Do not (unenforced) here.") == nil
    assert DocRules.citation("Do not. (see the docs)") == nil
  end

  @tag scenario: "verification/FR-056/S1"
  test "a dropped rule reads no rules.count and prints no number of rules", %{root: root} do
    {path, text} = List.keyfind(DocRules.docs(root), @testing, 0)

    File.write!(
      Path.join(root, path),
      String.replace(text, "A test must name its scenario. (check: test/a_test.exs)\n", "")
    )

    File.rm!(Path.join(root, "docs/rules.count"))

    DocRules.main([], root)
    assert_received {:mix_shell, :info, [line]}
    assert line == "doc_rules: every rule names its check; 1 unenforced (ceiling 1)"
  end

  describe "byte rows against a base" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    import Gatehouse.DocsRepo, only: [sized: 1]

    defp docs_repo!(dir, files, docs \\ ""), do: Gatehouse.DocsRepo.lane!(dir, files, docs)

    @tag scenario: "verification/FR-056/S2"
    test "a file the diff grows past its row is reported and passes", %{tmp_dir: dir} do
      docs_repo!(dir, %{
        "docs/conventions.md" => sized(100),
        "docs/bytes.ceiling" => "CLAUDE.md 600\ndocs/conventions.md 120\n"
      })

      GitFixture.put!(dir, "docs/conventions.md", sized(200))

      assert {:warned, text} = DocRules.main([], dir)
      assert text == "docs/conventions.md: 200 bytes, over its row of 120 in docs/bytes.ceiling"
    end

    @tag scenario: "verification/FR-056/S3"
    test "a new file is reported and passes", %{tmp_dir: dir} do
      docs_repo!(dir, %{"docs/bytes.ceiling" => "CLAUDE.md 600\n"})
      GitFixture.put!(dir, "docs/new-topic.md", sized(40))

      assert {:warned, "docs/new-topic.md: 40 bytes and no row in docs/bytes.ceiling"} =
               DocRules.main([], dir)
    end

    @tag scenario: "verification/FR-056/S4"
    test "write only lowers, and only past two bands", %{tmp_dir: dir} do
      docs_repo!(dir, %{
        "docs/a.md" => sized(9000),
        "docs/b.md" => sized(10_000),
        "docs/c.md" => sized(12_000),
        "docs/bytes.ceiling" =>
          "CLAUDE.md 600\ndocs/a.md 11000\ndocs/b.md 11000\ndocs/c.md 11000\n"
      })

      DocRules.main(["--write"], dir)

      assert File.read!(Path.join(dir, "docs/bytes.ceiling")) ==
               "CLAUDE.md 600\ndocs/a.md 9900\ndocs/b.md 11000\ndocs/c.md 11000\n"
    end

    @tag scenario: "verification/FR-056/S5"
    test "a cold doc has no row and is never reported", %{tmp_dir: dir} do
      docs_repo!(
        dir,
        %{"docs/measurements/2026.md" => sized(100), "docs/bytes.ceiling" => "CLAUDE.md 600\n"},
        ~S|, cold: ["docs/measurements/*.md"]|
      )

      GitFixture.put!(dir, "docs/measurements/2026.md", sized(20_100))

      assert DocRules.main(["--write"], dir) == :ok
      assert File.read!(Path.join(dir, "docs/bytes.ceiling")) == "CLAUDE.md 600\n"
    end
  end

  test "a file over its row or with no row is reported", %{root: root} do
    ceilings = DocRules.byte_ceilings(root)
    assert Limits.check(DocRules.docs(root), ceilings, "the byte ceiling").notes == []

    grown = with_paragraph(DocRules.docs(root), @testing, String.duplicate("Prose. ", 40))
    size = byte_size(elem(List.keyfind(grown, @testing, 0), 1))
    assert [note] = Limits.check(grown, ceilings, "docs/bytes.ceiling").notes
    assert note =~ "#{@testing}: #{size} bytes, over its row of 200 in docs/bytes.ceiling"

    added = DocRules.docs(root) ++ [{"docs/new.md", "# New\n"}]
    assert [note] = Limits.check(added, ceilings, "docs/bytes.ceiling").notes
    assert note =~ "docs/new.md: 6 bytes and no row in docs/bytes.ceiling"
  end

  test "--write lowers rows and the ceiling and never raises them" do
    text = "# bytes\nCLAUDE.md 500\ndocs/a.md 300\ndocs/gone.md 9\n"
    lowered = DocRules.lower_bytes(text, %{"CLAUDE.md" => 420, "docs/a.md" => 350})

    assert lowered == "# bytes\nCLAUDE.md 420\ndocs/a.md 300\n"
    assert DocRules.read_bytes(lowered) == %{"CLAUDE.md" => 420, "docs/a.md" => 300}

    assert DocRules.lower_ceiling("# comment\n68\n", 60) == "# comment\n60\n"
    assert DocRules.lower_ceiling("# comment\n68\n", 70) == "# comment\n68\n"
  end

  @tag subject: "testing/FR-930/S2"
  test "--write lowers a byte row and keeps its owner and end date" do
    text = "CLAUDE.md 500  # owner: @ana until: 2027-01-01\n"

    assert DocRules.lower_bytes(text, %{"CLAUDE.md" => 420}) ==
             "CLAUDE.md 420  # owner: @ana until: 2027-01-01\n"

    assert DocRules.read_bytes(text) == %{"CLAUDE.md" => 500}
  end

  @tag subject: "testing/FR-303/S3/a-ceiling-for-a-missing-path-fails"
  test "a byte row for a missing doc fails, naming it, and --write drops it", %{root: root} do
    DocRules.main(["--write"], root)
    ceiling = Path.join(root, "docs/bytes.ceiling")
    File.write!(ceiling, File.read!(ceiling) <> "docs/gone.md 9\n")

    assert_raise Mix.Error, ~r/docs\/gone.md is no doc this check reads/, fn ->
      DocRules.main([], root)
    end

    DocRules.main(["--write"], root)
    refute File.read!(ceiling) =~ "docs/gone.md"
  end

  test "main reports, writes and raises on an uncited rule", %{root: root} do
    DocRules.main(["--write"], root)
    assert_received {:mix_shell, :info, ["doc_rules: every rule names its check" <> _]}
    assert File.read!(Path.join(root, "docs/bytes.ceiling")) =~ "AGENTS.md 69\n"

    File.write!(Path.join(root, "AGENTS.md"), "You must cite.\n")

    assert_raise Mix.Error, ~r/AGENTS.md:1: a rule with neither/, fn ->
      DocRules.main([], root)
    end
  end

  @tag scenario: "verification/FR-1001/S1"
  test "docs that hold no rule paragraph are warned, read 0 rule paragraphs", %{root: root} do
    for path <- DocRules.paths(root), do: File.write!(Path.join(root, path), "Plain prose.\n")

    assert {:warned, text} = DocRules.main([], root)
    assert text =~ "read 0 rule paragraphs"
  end

  describe "rule words in another language" do
    @secret "\u{0421}\u{0435}\u{043A}\u{0440}\u{0435}\u{0442}\u{044B} \u{043D}\u{0435}\u{043B}\u{044C}\u{0437}\u{044F} \u{0445}\u{0440}\u{0430}\u{043D}\u{0438}\u{0442}\u{044C} \u{0432} \u{0440}\u{0435}\u{043F}\u{043E}\u{0437}\u{0438}\u{0442}\u{043E}\u{0440}\u{0438}\u{0438}."

    defp with_rule_words(root, rule_words) do
      config = root |> Path.join(".gatehouse.exs") |> File.read!()

      File.write!(
        Path.join(root, ".gatehouse.exs"),
        String.replace(config, "docs: [", "docs: [rule_words: #{inspect(rule_words)}, ")
      )
    end

    @tag scenario: "verification/FR-1001/S2"
    test "a paragraph with a configured word and no citation is an uncited rule", %{root: root} do
      with_rule_words(
        root,
        "\u{043D}\u{0435}\u{043B}\u{044C}\u{0437}\u{044F}|\u{0437}\u{0430}\u{043F}\u{0440}\u{0435}\u{0449}\u{0435}\u{043D}\u{043E}"
      )

      File.write!(
        Path.join(root, "docs/ru.md"),
        "# \u{041F}\u{0440}\u{0430}\u{0432}\u{0438}\u{043B}\u{0430}\n\n#{@secret}\n"
      )

      assert_raise Mix.Error,
                   ~r/docs\/ru.md:3: a rule with neither `\(check: .*` nor `\(unenforced\)`/,
                   fn ->
                     DocRules.main([], root)
                   end
    end

    @tag scenario: "verification/FR-1001/S2"
    test "without the setting the paragraph is prose" do
      assert DocRules.rules(@secret) == []

      assert {[{:uncited, "ru.md", 1}], 0} =
               DocRules.findings(
                 [{"ru.md", @secret}],
                 &is_binary/1,
                 DocRules.rule_pattern("\u{043D}\u{0435}\u{043B}\u{044C}\u{0437}\u{044F}")
               )
    end
  end
end
