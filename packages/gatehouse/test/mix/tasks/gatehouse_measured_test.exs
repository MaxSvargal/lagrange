defmodule Mix.Tasks.GatehouseMeasuredTest do
  @moduledoc "`gates/FR-023`: the measurements page keeps one line per heading within its row; the record goes to the year file."
  use ExUnit.Case, async: true

  alias Gatehouse.DocRules.Limits
  alias Gatehouse.Measured

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @page "docs/agents/measurements.md"
  @year "docs/measurements/2026.md"
  @row "docs/agents/bytes.ceiling"
  @heading "A no-op root compile (`testing/FR-1053`)"

  defp fixture(root) do
    write(root, @page, """
    # Measurements

    ## From [`testing.md`](testing.md)

    ### #{@heading}

    MEASURED 2026-11-05: 9.26 s to 1.71 s. Record: `keep-a-no-op-compile`.

    ### Disk floors

    MEASURED 2026-11-06: a `_build` 470 MiB.
    """)

    write(root, @year, """
    # Measurements, 2026

    ## From [`testing.md`](../agents/testing.md)

    ### #{@heading}

    MEASURED 2026-11-05: 9.26 s to 1.71 s, the full run.
    """)
  end

  defp write(root, path, body) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), body)
  end

  defp read(root, path), do: File.read!(Path.join(root, path))

  defp check(root, limit),
    do: Limits.check([{@page, read(root, @page)}], %{@page => limit}, @row)

  @tag scenario: "gates/FR-023/S1"
  test "a lane records a figure: the year file gains it, the page swaps its line", %{
    tmp_dir: root
  } do
    fixture(root)
    assert check(root, 2676) == %{failures: [], notes: []}

    assert :ok = Measured.record(root, @heading, "2026-11-16", "1.71 s to 1.20 s.\nThe full run.")

    page = read(root, @page)
    assert page =~ "### #{@heading}\n\nMEASURED 2026-11-16: 1.71 s to 1.20 s.\n"
    refute page =~ "MEASURED 2026-11-05"
    refute page =~ "The full run."
    assert page =~ "MEASURED 2026-11-06: a `_build` 470 MiB."

    year = read(root, @year)
    assert year =~ "MEASURED 2026-11-05: 9.26 s to 1.71 s, the full run."
    assert year =~ "MEASURED 2026-11-16: 1.71 s to 1.20 s.\nThe full run.\n"
    assert check(root, 2676) == %{failures: [], notes: []}
  end

  @tag scenario: "gates/FR-023/S2"
  test "a page over its row is reported with its bytes and row and names the command", %{
    tmp_dir: root
  } do
    write(root, @page, String.duplicate("x", 19_869) <> "\n")

    assert %{failures: [], notes: [note]} = check(root, 2676)

    assert note =~ "#{@page}: 19870 bytes, over its row of 2676"
    assert note =~ "mix gatehouse.measured"
  end

  @tag scenario: "gates/FR-023/S3"
  test "an unknown heading fails naming it and changes no file", %{tmp_dir: root} do
    fixture(root)
    before = {read(root, @page), read(root, @year)}

    assert {:error, reason} = Measured.record(root, "No such figure", "2026-11-16", "1 s.")

    assert reason =~ "No such figure"
    assert {read(root, @page), read(root, @year)} == before

    assert_raise Mix.Error, ~r/No such figure/, fn ->
      Gatehouse.Config.with_scoped(:root, root, fn ->
        Mix.Tasks.Gatehouse.Measured.run(["No such figure", "2026-11-16", "1 s."])
      end)
    end
  end
end
