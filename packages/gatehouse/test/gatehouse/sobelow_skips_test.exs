defmodule Gatehouse.SobelowSkipsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Sobelow

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin_to_term "Misc.BinToTerm: Unsafe `binary_to_term`"
  @flagged "{:ok, binary} -> :erlang.binary_to_term(binary)"
  @source """
  defmodule App do
    def read(binary) do
      case {:ok, binary} do
        #{@flagged}
      end
    end
  end
  """

  setup %{tmp_dir: root} do
    dir = Path.join(root, "packages/app")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/app.ex"), @source)
    File.write!(Path.join(dir, "mix.exs"), "")
    {:ok, root: root, dir: dir}
  end

  defp skips(dir, rows) do
    lines = for row <- rows, do: Enum.join(row, "\t")

    File.write!(
      Path.join(dir, ".sobelow-skips.tsv"),
      Enum.join(["check\tfile\tline_text\treason" | lines], "\n")
    )
  end

  defp report(findings) do
    found =
      for {type, file, line} <- findings,
          do: %{"type" => type, "file" => file, "line" => line, "variable" => "binary"}

    JSON.encode!(%{
      "findings" => %{
        "high_confidence" => found,
        "medium_confidence" => [],
        "low_confidence" => []
      }
    })
  end

  defp flagged_line(dir) do
    lines = dir |> Path.join("lib/app.ex") |> File.read!() |> String.split("\n")
    1 + Enum.find_index(lines, &(&1 =~ "binary_to_term"))
  end

  defp review(%{root: root, dir: dir}, type \\ @bin_to_term) do
    Sobelow.review(dir, report([{type, "packages/app/lib/app.ex", flagged_line(dir)}]), root)
  end

  defp reviewed_skip(dir),
    do: skips(dir, [["Misc.BinToTerm", "lib/app.ex", @flagged, "our own cache"]])

  @tag subject: "testing/FR-946/S1"
  test "testing/FR-946/S1 a skip survives ten lines inserted above it", context do
    reviewed_skip(context.dir)
    assert review(context) == []

    padding = String.duplicate("# moved down\n", 10)
    File.write!(Path.join(context.dir, "lib/app.ex"), padding <> @source)

    assert flagged_line(context.dir) == 14
    assert review(context) == []
  end

  @tag subject: "testing/FR-946/S1"
  test "testing/FR-946/S1 a finding named as sobelow names it matches the same row", context do
    reviewed_skip(context.dir)
    file = context.dir |> Path.join("lib/app.ex") |> String.trim_leading("/")

    assert Sobelow.review(context.dir, report([{@bin_to_term, file, 4}]), context.root) == []
  end

  @tag subject: "testing/FR-946/S2"
  test "testing/FR-946/S2 editing the flagged line ends the skip", context do
    reviewed_skip(context.dir)
    edited = String.replace(@source, "binary_to_term(binary)", "binary_to_term(binary, [])")
    File.write!(Path.join(context.dir, "lib/app.ex"), "\n" <> edited)

    assert [problem] = review(context)
    assert problem =~ "Misc.BinToTerm at lib/app.ex:5"
  end

  @tag subject: "testing/FR-946/S3"
  test "testing/FR-946/S3 another check on the same line is not skipped", context do
    reviewed_skip(context.dir)

    assert [problem] = review(context, "Misc.FilePath: Insecure use of `File` and `Path`")
    assert problem =~ "Misc.FilePath at lib/app.ex:4"
  end

  @tag subject: "testing/FR-946/S4"
  test "testing/FR-946/S4 a row without a reason fails naming the row", context do
    skips(context.dir, [["Misc.BinToTerm", "lib/app.ex", @flagged, " "]])

    assert review(context) == [
             ".sobelow-skips.tsv:2 skips Misc.BinToTerm in lib/app.ex with no reason"
           ]
  end

  @tag subject: "testing/FR-946/S5"
  test "testing/FR-946/S5 a non-empty .sobelow-skips fails before any scan", context do
    File.write!(
      Path.join(context.dir, ".sobelow-skips"),
      "#{@bin_to_term},lib/app.ex:4,77BFD8E\n"
    )

    assert [problem] = Sobelow.scan(context.dir, context.root, [])
    assert problem =~ ".sobelow-skips.tsv"
    assert problem =~ "mix gatehouse.sobelow.migrate"
  end

  @tag subject: "testing/FR-946/S5"
  test "testing/FR-946/S5 the migration keys each row by its line, once",
       context do
    File.write!(
      Path.join(context.root, ".gatehouse.exs"),
      ~s|[sobelow: [projects: "packages/*"]]|
    )

    File.write!(
      Path.join(context.dir, ".sobelow-skips"),
      "#{@bin_to_term},lib/app.ex:4,77BFD8E\n"
    )

    assert Sobelow.migrate(context.root) == [{"packages/app", 1}]
    refute File.exists?(Path.join(context.dir, ".sobelow-skips"))

    assert File.read!(Path.join(context.dir, ".sobelow-skips.tsv")) ==
             "check\tfile\tline_text\treason\nMisc.BinToTerm\tlib/app.ex\t#{@flagged}\t\n"

    assert review(context) == [
             ".sobelow-skips.tsv:2 skips Misc.BinToTerm in lib/app.ex with no reason"
           ]

    File.write!(
      Path.join(context.dir, ".sobelow-skips"),
      "#{@bin_to_term},lib/app.ex:4,77BFD8E\n"
    )

    assert Sobelow.migrate(context.root) == [{"packages/app", 0}]
  end

  test "the migration takes the reason a SOBELOW-SKIPS.md row gives", context do
    File.write!(
      Path.join(context.root, ".gatehouse.exs"),
      ~s|[sobelow: [projects: "packages/*"]]|
    )

    File.write!(
      Path.join(context.dir, ".sobelow-skips"),
      "#{@bin_to_term},lib/app.ex:4,77BFD8E\n"
    )

    File.write!(Path.join(context.dir, "SOBELOW-SKIPS.md"), """
    | # | Site | Sobelow's reading | The control it cannot see |
    |:--|:--|:--|:--|
    | 1 | `lib/app.ex:4` | `Misc.BinToTerm` | The binary is the app's own cache file. |
    """)

    Sobelow.migrate(context.root)

    assert File.read!(Path.join(context.dir, ".sobelow-skips.tsv")) =~
             "\t#{@flagged}\tThe binary is the app's own cache file.\n"

    assert review(context) == []
  end
end
