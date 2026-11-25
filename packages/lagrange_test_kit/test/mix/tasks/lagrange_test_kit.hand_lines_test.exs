defmodule Mix.Tasks.LagrangeTestKit.HandLinesDeclarationTest do
  @moduledoc """
  `testing/FR-1272`: the hand-written test lines and `custom` escapes of each
  inventory declaration, and the lines that grade a gate tool, only fall.
  """
  # protects: testing/FR-1272
  # Sync: shared_state -- each case runs the Mix task, whose shell is the node's.
  use ExUnit.Case, async: false

  alias KitTest.HandLines.Shop
  alias LagrangeTestKit.HandLines
  alias Mix.Tasks.LagrangeTestKit.HandLines, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @note "KitTest.HandLines.Note"

  defp write(dir, rel, count, text) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, String.duplicate("# filler\n", count - 1) <> text <> "\n")
  end

  defp ledger(dir), do: Path.join(dir, "hand_lines.ceiling")

  defp run(dir, args \\ []) do
    LagrangeTestKit.Shell.capture()

    Task.run(
      [
        "--domains",
        inspect(Shop),
        "--file",
        ledger(dir),
        "--tests",
        Path.join(dir, "**/*_test.exs")
      ] ++
        args
    )
  end

  defp rows(dir), do: dir |> ledger() |> File.read!() |> String.split("\n", trim: true)

  setup %{tmp_dir: dir} do
    write(dir, "note_test.exs", 40, "test of `Note`")
    File.write!(ledger(dir), "#{@note} 40\n")
    :ok
  end

  @tag scenario: "testing/FR-1272/S1"
  @tag subject: "testing/FR-1272/S1/a-new-hand-test"
  test "a hand test over a declaration's row fails naming it, the count and the row", %{
    tmp_dir: dir
  } do
    write(dir, "new_test.exs", 12, "another of `Note`")

    error = assert_raise Mix.Error, fn -> run(dir) end
    assert error.message =~ @note
    assert error.message =~ "52"
    assert error.message =~ "40"
    assert rows(dir) == ["#{@note} 40"]
  end

  @tag scenario: "testing/FR-1272/S2"
  @tag subject: "testing/FR-1272/S2/a-derived-check-replaces-a-hand-test"
  test "a write lowers the row to the count, and raises none", %{tmp_dir: dir} do
    write(dir, "note_test.exs", 25, "test of `Note`")
    run(dir, ["--write"])
    assert "#{@note} 25" in rows(dir)

    write(dir, "note_test.exs", 30, "test of `Note`")
    run(dir, ["--write"])
    assert "#{@note} 25" in rows(dir)
  end

  @tag scenario: "testing/FR-1272/S3"
  @tag subject: "testing/FR-1272/S3/a-raise-with-a-reason"
  test "a row whose line names its change passes and takes the count", %{tmp_dir: dir} do
    tail = "# change: tax rounding needs a hand example"
    File.write!(ledger(dir), "#{@note} 40 #{tail}\n")
    write(dir, "new_test.exs", 12, "another of `Note`")

    run(dir)
    assert "#{@note} 52 #{tail}" in rows(dir)
  end

  @tag subject: "testing/FR-1272/gate-tool-lines"
  test "a test that grades a gate tool counts against gate_tool, which only falls", %{
    tmp_dir: dir
  } do
    write(dir, "gates_test.exs", 9, "Gatehouse.Gates.run_check(Check, root) # `Note`")
    files = for path <- Path.wildcard(Path.join(dir, "*_test.exs")), do: {path, File.read!(path)}

    counts = HandLines.count([KitTest.HandLines.Note], files)
    assert counts["gate_tool"] == 9
    assert counts[@note] == 40

    ceiling = "#{@note} 40\ngate_tool 8 # change: a-new-gate\n"
    assert [{"gate_tool", 9, _row}] = HandLines.over(counts, ceiling)
    assert HandLines.raised(counts, ceiling) == ceiling
  end

  @tag subject: "testing/FR-1272/custom-escapes"
  test "a declaration's custom escapes have a row of their own, 0 where it has none" do
    entry = %{declaration: KitTest.HandLines.Note, custom: 1}

    counts =
      HandLines.escapes([entry, %{entry | declaration: KitTest.HandLines.Order, custom: 0}])

    assert counts == %{"#{@note}/custom" => 1}

    assert [{key, 1, _row}] = HandLines.over(counts, "#{@note} 40\n")
    assert key == "#{@note}/custom"
    assert HandLines.over(counts, "#{@note} 40\n#{@note}/custom 1\n") == []
    assert HandLines.over(counts, "") == []
    both = Map.put(counts, @note, 40)
    assert HandLines.write(both, "#{@note} 40\n") == "#{@note} 40\n"
  end
end
