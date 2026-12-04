defmodule Mix.Tasks.LagrangeTestKit.HandLinesTest do
  @moduledoc "`testing/FR-1263`: hand-written test lines per resource only fall."
  use ExUnit.Case, async: true

  alias KitTest.HandLines.{Note, Order}
  alias LagrangeTestKit.HandLines

  defp lines(n, text), do: String.duplicate("# filler\n", n - 1) <> text <> "\n"

  defp resources, do: [Note, Order]

  defp tests(extra) do
    [
      {"test/note_test.exs", lines(100, "Shop.archive_note(note)")},
      {"test/order_test.exs", lines(20, "the `Order` is placed")},
      {"test/gate_test.exs", lines(7, "assert true")},
      {"test/derived_test.exs", lines(50, "use Lagrange.Examples.Domain, domain: Shop # `Note`")}
      | extra
    ]
  end

  @tag subject: "testing/FR-1263/a-file-counts-for-each-resource-it-names"
  test "a file counts toward each resource it names, a derived suite toward none" do
    counts =
      HandLines.count(resources(), tests([{"test/both_test.exs", lines(20, "`Note` `Order`")}]))

    assert counts[inspect(Note)] == 120
    assert counts[inspect(Order)] == 40
    assert counts["(none)"] == 7
  end

  @tag scenario: "testing/FR-1263/S1"
  test "a hand-written test beside a derived one fails naming the resource, the count and the row" do
    ceiling = "#{inspect(Note)} 120\n#{inspect(Order)} 40\n(none) 7\n"
    both = {"test/new_test.exs", lines(30, "#{inspect(Note)} and #{inspect(Order)}")}

    assert [] = HandLines.over(HandLines.count(resources(), tests([])), ceiling)
    counts = HandLines.count(resources(), tests([both]))

    assert [{note, 130, note_row}, {order, 50, _order_row}] =
             Enum.sort(HandLines.over(counts, ceiling))

    assert note == inspect(Note)
    assert note_row == "#{inspect(Note)} 120"
    assert order == inspect(Order)
  end

  @tag scenario: "testing/FR-1263/S2"
  test "a deletion lowers the row when written, and writing never raises one" do
    ceiling = "#{inspect(Note)} 120\n#{inspect(Order)} 10\n"
    shorter = [{"test/note_test.exs", lines(80, "Shop.archive_note(note)")}]
    counts = HandLines.count(resources(), shorter ++ tl(tests([])))

    written = HandLines.write(counts, ceiling)
    assert written =~ "#{inspect(Note)} 80\n"
    assert written =~ "#{inspect(Order)} 10\n"
    assert written =~ "(none) 7\n"
  end
end

defmodule Mix.Tasks.LagrangeTestKit.HandLinesRunTest do
  # protects: testing/FR-1263/S1 S2 - hand-written test lines per resource only fall
  # Sync: shared_state -- each case runs the Mix task, whose shell is the node's.
  use ExUnit.Case, async: false

  alias Mix.Tasks.LagrangeTestKit.HandLines

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @note "KitTest.HandLines.Note"
  @other "KitTest.HandLines.Order"

  defp test_file(dir, name, mentions, lines) do
    body = Enum.map(mentions, &"alias #{&1}\n")
    filler = List.duplicate("# line\n", lines - length(body))
    path = Path.join([dir, "test", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [body | filler])
    path
  end

  defp hand_lines(dir, extra \\ []) do
    LagrangeTestKit.Shell.capture()

    HandLines.run(
      [
        "--domain",
        "KitTest.HandLines.Shop",
        "--tests",
        Path.join(dir, "test"),
        "--ceiling",
        Path.join(dir, "hand_lines.ceiling")
      ] ++ extra
    )
  end

  defp rows(dir), do: File.read!(Path.join(dir, "hand_lines.ceiling"))

  @tag scenario: "testing/FR-1263/S1"
  test "a hand-written test that names a resource above its row fails", %{tmp_dir: dir} do
    test_file(dir, "note_test.exs", [@note], 120)
    test_file(dir, "other_test.exs", [@other], 10)
    test_file(dir, "tools_test.exs", [], 7)
    assert :ok = hand_lines(dir, ["--write"])

    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 120$/m
    assert rows(dir) =~ ~r/^\(none\) 7$/m
    assert :ok = hand_lines(dir)

    test_file(dir, "both_test.exs", [@note, @other], 30)

    error = assert_raise Mix.Error, fn -> hand_lines(dir) end

    assert error.message =~ "#{@note} 150: above the row 120"
    assert error.message =~ "#{@other} 40: above the row 10"
  end

  @tag subject: "testing/FR-1263/a-derived-suite-counts-for-no-resource"
  test "a derived suite counts for no resource", %{tmp_dir: dir} do
    test_file(dir, "note_test.exs", [@note], 20)

    File.write!(
      Path.join([dir, "test", "derived_test.exs"]),
      "defmodule DerivedTest do\n  use Lagrange.Examples.Domain, domain: KitTest.HandLines.Shop\n  # #{@note}\nend\n"
    )

    hand_lines(dir, ["--write"])

    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 20$/m
    assert rows(dir) =~ ~r/^\(none\) 0$/m
  end

  @tag scenario: "testing/FR-1263/S2"
  test "a deletion lowers the row, and --write never raises one", %{tmp_dir: dir} do
    test_file(dir, "note_test.exs", [@note], 80)
    extra = test_file(dir, "note_extra_test.exs", ["`Note`"], 40)
    hand_lines(dir, ["--write"])
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 120$/m

    File.rm!(extra)
    hand_lines(dir, ["--write"])
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 80$/m

    test_file(dir, "note_extra_test.exs", [@note], 40)
    hand_lines(dir, ["--write"])
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 80$/m
  end
end
