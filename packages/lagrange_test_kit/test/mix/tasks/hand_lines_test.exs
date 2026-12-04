defmodule Mix.Tasks.LagrangeTestKit.HandLinesTest do
  # protects: testing/FR-1263/S1 S2 - hand-written test lines per resource only fall
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Mix.Tasks.LagrangeTestKit.HandLines

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @note "KitTest.Inventoried.Code"
  @other "KitTest.Customized.Code"

  defp test_file(dir, name, mentions, lines) do
    body = Enum.map(mentions, &"alias #{&1}\n")
    filler = List.duplicate("# line\n", lines - length(body))
    path = Path.join([dir, "test", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [body | filler])
    path
  end

  defp hand_lines(dir, extra \\ []) do
    HandLines.run(
      [
        "--domain",
        "KitTest.Inventoried",
        "--domain",
        "KitTest.Customized",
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
    capture_io(fn -> assert :ok = hand_lines(dir, ["--write"]) end)

    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 120$/m
    assert rows(dir) =~ ~r/^\(none\) 7$/m
    capture_io(fn -> assert :ok = hand_lines(dir) end)

    test_file(dir, "both_test.exs", [@note, @other], 30)

    error =
      assert_raise Mix.Error, fn -> capture_io(fn -> hand_lines(dir) end) end

    assert error.message =~ "#{@note} 150: above the row 120"
    assert error.message =~ "#{@other} 40: above the row 10"
  end

  test "a derived suite counts for no resource", %{tmp_dir: dir} do
    test_file(dir, "note_test.exs", [@note], 20)

    File.write!(
      Path.join([dir, "test", "derived_test.exs"]),
      "defmodule DerivedTest do\n  use Lagrange.Examples.Domain, domain: KitTest.Inventoried\n  # #{@note}\nend\n"
    )

    capture_io(fn -> hand_lines(dir, ["--write"]) end)

    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 20$/m
    assert rows(dir) =~ ~r/^\(none\) 0$/m
  end

  @tag scenario: "testing/FR-1263/S2"
  test "a deletion lowers the row, and --write never raises one", %{tmp_dir: dir} do
    test_file(dir, "note_test.exs", [@note], 80)
    extra = test_file(dir, "note_extra_test.exs", ["`Code`"], 40)
    capture_io(fn -> hand_lines(dir, ["--write"]) end)
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 120$/m

    File.rm!(extra)
    capture_io(fn -> hand_lines(dir, ["--write"]) end)
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 80$/m

    test_file(dir, "note_extra_test.exs", [@note], 40)
    capture_io(fn -> hand_lines(dir, ["--write"]) end)
    assert rows(dir) =~ ~r/^#{Regex.escape(@note)} 80$/m
  end
end
