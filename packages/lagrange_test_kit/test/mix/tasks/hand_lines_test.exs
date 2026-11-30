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
