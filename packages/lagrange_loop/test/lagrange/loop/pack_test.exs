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

  test "the owner of the requested function precedes unrelated fallback spans", %{tmp_dir: dir} do
    source =
      Enum.map_join(1..8, "\n", fn i ->
        "defmodule Part#{i} do\n  def work#{i}(), do: :ok\nend"
      end)

    tree(dir, %{"lib/a.ex" => source})
    pack = Pack.build(dir, task(%{text: "work8/0", paths: ["lib/a.ex"]}))
    assert pack =~ "`Part8` 22-24"
    assert pack =~ "`work8/0` at 23"
    refute pack =~ "`Part1`"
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

  test "the previous error fits its byte allowance including the ellipsis", %{tmp_dir: dir} do
    red = String.duplicate("é", 210)
    pack = dir |> tree() |> Pack.build(task(), red: red)
    assert pack =~ "Last red of this task: " <> String.duplicate("é", 198) <> "..."
    assert String.valid?(pack)

    fixed = Pack.build(dir, task(), red: "a.ex:4 " <> red <> " (fix: retry the check)")
    assert fixed =~ "a.ex:4 "
    assert fixed =~ "... (fix: retry the check)"
    assert String.valid?(fixed)

    exact = "a.ex:4 (fix: " <> String.duplicate("é", 193) <> ")"
    assert byte_size(exact) == 400
    assert Pack.build(dir, task(), red: exact) =~ exact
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
    head = "## Context pack\n\nFiles and tests the task names (path, lines, spans):\n"
    body = head <> Enum.map_join(1..4, "\n", &"- `lib/f#{&1}.ex` 2 lines")
    cap = byte_size(body <> "\n(pack cut at 000 bytes, 6 lines left out)")

    pack = Pack.build(dir, task(%{paths: paths, text: "none"}), cap: cap)

    assert byte_size(pack) == cap
    assert length(Regex.scan(~r/^- `lib\/f\d+\.ex` 2 lines$/m, pack)) == 4
    assert pack =~ ~r/\(pack cut at #{cap} bytes, 6 lines left out\)\z/
  end

  test "a byte boundary keeps a whole task or omits it, including the cut notice", %{tmp_dir: dir} do
    tree(dir)
    one = task(%{text: String.duplicate("é", 50), paths: []})
    full = Pack.build(dir, one, text: true)
    size = byte_size(full)

    assert Pack.build(dir, one, text: true, cap: size) == full

    for cap <- 1..(size - 1) do
      pack = Pack.build(dir, one, text: true, cap: cap)
      assert byte_size(pack) <= cap
      assert String.valid?(pack)
      refute pack =~ "é"
    end
  end

  @tag scenario: "coding-loop/FR-1873/S2"
  test "zero is off", %{tmp_dir: dir} do
    assert dir |> tree() |> Pack.build(task(), cap: 0) == ""
    assert Pack.build(dir, task(%{paths: []})) == ""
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
