defmodule Lagrange.Loop.ImportDecisionsTest do
  # protects: coding-loop/FR-232 the existing decision rows are imported
  # once, fitted to the decision schema, and the source is left as it was.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp row(fields), do: Enum.join(fields, "\t") <> "\n"

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp source!(dir, rows) do
    path = Path.join(dir, "decisions.tsv")
    File.write!(path, row(~w(date session repo what why evidence undo)) <> Enum.join(rows))
    path
  end

  defp decisions(root), do: Orchestrator.list(root, kind: "decision")

  @rows [
    [
      "2026-10-01",
      "s1",
      "lagrange",
      "hold a",
      String.duplicate("y", 300),
      "abc1234",
      "mix lagrange.loop resume --change a"
    ],
    ["2026-10-02", "s2", "lagrange", "land b", "green", "lib/b.ex:3", ""],
    ["2026-10-03", "s3", "lagrange", "park c", "red twice", "decision:d1", "none"]
  ]

  @tag scenario: "coding-loop/FR-232/S1"
  test "rows become decisions", %{dir: dir} do
    root = fixture(dir)
    path = source!(dir, Enum.map(@rows, &row/1))
    before = File.read!(path)

    out = loop!(root, ["import", "decisions", path])

    assert out =~ "3 imported, 0 skipped as already present, 1 cut, 0 dropped"
    assert [a, b, c] = decisions(root)
    assert String.length(a.data["why"]) == 140
    assert a.session == "s1"
    assert DateTime.to_date(a.inserted_at) == ~D[2026-10-01]
    assert b.data["undo"] == "none"
    assert c.data["evidence"] == ["decision:d1"]
    assert File.read!(path) == before
  end

  @tag scenario: "coding-loop/FR-232/S2"
  test "a second import adds nothing", %{dir: dir} do
    root = fixture(dir)
    path = source!(dir, Enum.map(@rows, &row/1))
    loop!(root, ["import", "decisions", path])

    [first | rest] = String.split(File.read!(path), "\n", parts: 2)

    File.write!(
      path,
      first <>
        "\n" <> row(["2026-10-04", "s4", "lagrange", "drop d", "dup", "abcdef0", ""]) <> hd(rest)
    )

    assert loop!(root, ["import", "decisions", path]) =~ "1 imported, 3 skipped"
    assert loop!(root, ["import", "decisions", path]) =~ "0 imported, 4 skipped"

    assert Enum.sort(Enum.map(decisions(root), & &1.text)) == [
             "drop d",
             "hold a",
             "land b",
             "park c"
           ]
  end

  @tag scenario: "coding-loop/FR-232/S3"
  test "evidence that is not a reference is dropped and counted", %{dir: dir} do
    root = fixture(dir)

    path =
      source!(dir, [
        row(["2026-10-05", "s5", "lagrange", "keep e", "why", "abc1234 see-chat lib/a.ex:3", ""])
      ])

    assert loop!(root, ["import", "decisions", path]) =~
             "1 imported, 0 skipped as already present, 0 cut, 1 dropped"

    assert [%{data: %{"evidence" => ["abc1234", "lib/a.ex:3"]}}] = decisions(root)
  end
end
