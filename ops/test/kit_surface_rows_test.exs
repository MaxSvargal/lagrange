defmodule Ops.KitSurfaceRowsTest do
  @moduledoc "`testing/FR-055` S6 to S8: the kit check reads the configured hygiene rows."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Rows do
    @moduledoc false
    def rules do
      [
        %{name: :naps, instead: "Thing.wait/1", hint: "", anchor: "a"},
        %{name: :sigils, instead: ~s(a prose remedy, "quoted"), hint: "", anchor: "a"},
        %{name: :links, instead: "a tree under the tmp dir", hint: "", anchor: "a"}
      ]
    end
  end

  defmodule Prose do
    @moduledoc false
    def rules do
      [
        %{name: :sandbox, instead: "the kit's case template", hint: "", anchor: "a"},
        %{name: :tmp_dir, instead: "@tag tmp_dir: Tmp.run()", hint: "", anchor: "a"},
        %{name: :link, instead: "a tree on_exit removes", hint: "", anchor: "a", kit: false}
      ]
    end
  end

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp root(tmp, rows, rules) do
    write(tmp, ".gatehouse.exs", "[source_rules: [hygiene: [rows: #{inspect(rules)}]]]")
    write(tmp, "packages/a/lib/a/test_hygiene.ex", "defmodule A.TestHygiene do\nend\n")

    write(tmp, "kit/lib/lagrange_test_kit.ex", """
    defmodule LagrangeTestKit do
      @moduledoc "A kit."
      @surface #{inspect(rows, limit: :infinity)}
      @doc "The surface."
      def surface, do: @surface
    end
    """)

    [root: tmp, kit: Path.join(tmp, "kit"), practices: nil]
  end

  defp messages(opts) do
    for %{file: file, message: "hygiene rule " <> _ = message} <- Ops.KitSurface.kit(opts),
        do: {file, message}
  end

  @tag scenario: "testing/FR-055/S6"
  test "the configured rows module is read, every rule of it, sigils too", %{tmp_dir: tmp} do
    found = messages(root(tmp, [], Rows))

    for rule <- [":naps", ":sigils", ":links"] do
      assert Enum.any?(found, fn {file, message} ->
               file == "Ops.KitSurfaceRowsTest.Rows" and message =~ "hygiene rule #{rule} "
             end),
             inspect(found)
    end

    refute Enum.any?(found, fn {file, _message} -> file =~ "test_hygiene.ex" end)
  end

  @tag scenario: "testing/FR-055/S7"
  test "an entry that replaces a rule puts it on the surface", %{tmp_dir: tmp} do
    case_row = %{
      entry: {:use, LagrangeTestKit.DataCase},
      practice: "a",
      replaces: [:sandbox],
      example: "x"
    }

    tag_row = %{entry: {:tag, :tmp_dir}, practice: "a", replaces: [:other], example: "x"}

    found = messages(root(tmp, [case_row, tag_row], Prose))
    refute Enum.any?(found, fn {_file, message} -> message =~ ":sandbox" end), inspect(found)

    found = messages(root(tmp, [%{case_row | replaces: [:other]}, tag_row], Prose))
    assert Enum.any?(found, fn {_file, message} -> message =~ "hygiene rule :sandbox " end)
  end

  @tag scenario: "testing/FR-055/S8"
  test "a valued tag reads by its name, and a rule that is not kit-facing is skipped", %{
    tmp_dir: tmp
  } do
    rows = [
      %{
        entry: {:use, LagrangeTestKit.DataCase},
        practice: "a",
        replaces: [:sandbox],
        example: "x"
      },
      %{entry: {:tag, :tmp_dir}, practice: "a", replaces: [:other], example: "x"}
    ]

    assert messages(root(tmp, rows, Prose)) == []

    write(tmp, "rows.ex", """
    defmodule Rows do
      @rows [
        %{name: :sandbox, instead: "the kit's case template"},
        %{name: :tmp_dir, instead: "@tag tmp_dir: Tmp.run()"},
        %{name: :link, instead: "a tree on_exit removes"}
      ]
    end
    """)

    found = messages(Keyword.put(root(tmp, rows, Prose), :hygiene, Path.join(tmp, "rows.ex")))
    assert [{"rows.ex", message}] = found
    assert message =~ "hygiene rule :link "
  end

  defmodule Sleep do
    @moduledoc false
    def rules, do: [%{name: :sleep, instead: "Clock.advance/1", hint: "", anchor: "a"}]
  end

  defp replaced(opts) do
    for %{message: message} <- Ops.KitSurface.kit(opts), message =~ " replaces ", do: message
  end

  @tag scenario: "testing/FR-1637/S1"
  test "a replaced name that is no rule fails, naming the entry and the name", %{tmp_dir: tmp} do
    row = %{
      entry: {LagrangeTestKit.Clock, :advance, 1},
      practice: "a",
      replaces: [:sleep, :naps],
      example: "x"
    }

    assert [message] = replaced(root(tmp, [row], Sleep))
    assert message =~ "LagrangeTestKit.Clock.advance/1"
    assert message =~ ":naps"
    refute message =~ "replaces :sleep"

    assert replaced(root(tmp, [%{row | replaces: [:sleep]}], Sleep)) == []
  end
end
