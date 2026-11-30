defmodule Lagrange.Loop.PackTest do
  # protects: coding-loop/FR-1872 a coder task gets its context pack, and
  # coding-loop/FR-1873 the pack is bounded by pack_bytes.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Config, Pack, Prompt}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @id "fix/FR" <> "-1"

  @a """
  defmodule Fix.A do
    def run(a, b), do: a + b
    def other, do: 1
  end

  defmodule Fix.B do
    def unnamed, do: 2
  end
  """

  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@id}` - sums

  Sums SHALL add.

  #### Scenario: adds {##{@id}/S1}
  - **GIVEN** two numbers
  - **THEN** their sum
  """

  defp tree(dir, extra \\ []) do
    files =
      %{
        "lib/a.ex" => @a,
        "test/a_test.exs" => "defmodule ATest do\n  # #{@id}/S1\n  test \"x\", do: :ok\nend\n",
        "openspec/changes/fix/specs/fix/spec.md" => @spec_text,
        "openspec/changes/fix/tasks.md" => String.duplicate("- [ ] 1.1 filler line\n", 400)
      }
      |> Map.merge(Map.new(extra))

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end

    dir
  end

  defp task(extra \\ %{}) do
    Map.merge(
      %{
        id: "1.1",
        change: "fix",
        text: "Edit `lib/a.ex`: `Fix.A.run/2` for `#{@id}/S1`, test `test/a_test.exs`",
        paths: ["lib/a.ex", "test/a_test.exs"],
        apps: []
      },
      extra
    )
  end

  @tag scenario: "coding-loop/FR-1872/S1"
  test "the pack names the task's files, spans and scenario lines", %{tmp_dir: dir} do
    pack = dir |> tree() |> Pack.build(task())

    assert pack =~ "`lib/a.ex` 8 lines"
    assert pack =~ "`Fix.A` 1-5"
    assert pack =~ "`run/2` at 2"
    assert pack =~ "`test/a_test.exs` 4 lines; `#{@id}/S1` at 2"
    refute pack =~ "Fix.B"
    refute pack =~ "other"
  end

  @tag scenario: "coding-loop/FR-1872/S2"
  test "a path missing from the tree is a new file", %{tmp_dir: dir} do
    pack = dir |> tree() |> Pack.build(task(%{paths: ["lib/new.ex"]}))
    assert pack =~ "`lib/new.ex` not in the tree (a new file)"
  end

  @tag scenario: "coding-loop/FR-1872/S3"
  test "task text only when asked, the red's first line always", %{tmp_dir: dir} do
    tree(dir)
    red = "tests red: a\nsecond line"
    without = Pack.build(dir, task(), red: red, text: false)
    with_text = Pack.build(dir, task(), red: red, text: true)

    for pack <- [without, with_text] do
      assert pack =~ "Last red of this task: tests red: a"
      refute pack =~ "second line"
    end

    refute without =~ "Task 1.1:"
    refute without =~ "Sums SHALL add"
    assert with_text =~ "Task 1.1: Edit `lib/a.ex`"
    assert with_text =~ "{##{@id}/S1}"
  end

  @tag scenario: "coding-loop/FR-1872/S3"
  test "a contract test path under its app resolves", %{tmp_dir: dir} do
    tree(dir, %{"packages/app_x/test/b_test.exs" => "x\n"})
    pack = Pack.build(dir, task(%{paths: ["test/b_test.exs"], apps: ["app_x"]}))
    assert pack =~ "`packages/app_x/test/b_test.exs` 1 lines"
  end

  @tag scenario: "coding-loop/FR-1872/S4"
  test "the prompts carry the pack once after the task body", %{tmp_dir: dir} do
    config = [session_tokens: 1000, soft_share: 0.8]
    fields = Prompt.fields(dir, task(), config, [max_turns: 5], 0)

    ctx = %{
      task: task(),
      skill: nil,
      fixed: fields,
      findings: [],
      passed: false,
      handoff: "HANDOFF",
      brief: "",
      switch: nil,
      notes: [],
      stall: nil,
      pack: "## Context pack\nPACKLINE"
    }

    for prompt <- [Prompt.first(ctx), Prompt.next(ctx)] do
      assert [before, rest] = String.split(prompt, "PACKLINE")
      assert before =~ "## Task 1.1 of change fix"
      refute rest =~ "PACKLINE"
    end

    plain = Map.delete(ctx, :pack)
    refute Prompt.first(plain) =~ "Context pack"
    refute Prompt.next(plain) =~ "Context pack"
  end

  @tag scenario: "coding-loop/FR-1873/S1"
  test "a cut is at a line boundary and counted", %{tmp_dir: dir} do
    paths = for i <- 1..10, do: "lib/f#{i}.ex"
    tree(dir, Map.new(paths, &{&1, "x\ny\n"}))
    line = "- `lib/f1.ex` 2 lines"
    head = "## Context pack\n\nFiles and tests the task names (path, lines, spans):\n"
    cap = byte_size(head) + 4 * (byte_size(line) + 1)

    pack = Pack.build(dir, task(%{paths: paths, text: "none"}), cap: cap)

    assert byte_size(pack) <= cap + 60
    assert length(Regex.scan(~r/^- `lib\/f\d+\.ex` 2 lines$/m, pack)) == 4
    assert pack =~ ~r/\(pack cut at #{cap} bytes, 6 lines left out\)\z/
  end

  @tag scenario: "coding-loop/FR-1873/S2"
  test "zero is off", %{tmp_dir: dir} do
    assert dir |> tree() |> Pack.build(task(), cap: 0) == ""
  end

  @tag scenario: "coding-loop/FR-1873/S3"
  test "the default is 6000" do
    assert Config.validate([])[:pack_bytes] == 6000
  end

  @tag scenario: "coding-loop/FR-1873/S4"
  test "the fixture task's pack holds every named line in a tenth of the change", %{tmp_dir: dir} do
    tree(dir)
    pack = Pack.build(dir, task(), text: false)

    change =
      for f <- ["tasks.md", "specs/fix/spec.md"], reduce: 0 do
        n -> n + byte_size(File.read!(Path.join([dir, "openspec/changes/fix", f])))
      end

    assert pack =~ "`Fix.A` 1-5" and pack =~ "`run/2` at 2" and pack =~ "`#{@id}/S1` at 2"
    assert byte_size(pack) * 10 < change
  end
end
