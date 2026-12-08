defmodule Gatehouse.EndingsTest do
  # protects: verification/FR-9136 and verification/FR-9137, a debt row or a
  # step's warning is named its notice days before its end, and a run told to
  # judge ahead fails what ends before then. Plain ExUnit: a gate check over
  # files and step structs, with no Ash resource the kit's rungs declare.
  use ExUnit.Case, async: true

  alias Gatehouse.{Endings, Gates, Step, Warns}
  alias Gatehouse.Bookkeeping.Debt

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-12-04]

  defp project(root, rows, section \\ "") do
    config = """
    [
      bookkeeping: [
        kinds: [baseline: ["baselines/*.tsv"]],
        ratchets: [{"baselines/opt_outs.tsv", owner: "@ana", debt: true}]#{section}
      ]
    ]
    """

    for {rel, body} <- [{".gatehouse.exs", config}, {"baselines/opt_outs.tsv", rows}] do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {_, 0} = System.cmd("git", ["add", "-A"], cd: root)
    root
  end

  defp row(key, until), do: "app\t#{key}\t1  # owner: @bo until: #{until}\n"

  defp window(name, until),
    do: %Step{
      name: name,
      run: fn _argv -> {:warned, "x"} end,
      fix: {:edit, "x"},
      warns: [change: "pay-#{name}", until: until]
    }

  @tag scenario: "verification/FR-9136/S1"
  test "a window and a debt row group within three days are named with their date and owner",
       %{tmp_dir: root} do
    project(
      root,
      row("A.B", "2026-12-06") <> row("A.C", "2026-12-06") <> row("A.D", "2027-01-30")
    )

    steps = [
      window("scr status", ~D[2026-12-07]),
      window("far", ~D[2026-12-08]),
      window("ended", ~D[2026-12-03])
    ]

    findings = Debt.findings(root, @today, steps: steps)

    assert Enum.all?(findings, &(not &1.blocking))

    assert [debt, scr] = Enum.map(findings, & &1.message)
    assert debt =~ "2 debt rows of `baselines/opt_outs.tsv` (`app\tA.B`, `app\tA.C`)"
    assert debt =~ ": ends on 2026-12-06, in 2 days (owner @bo)"

    assert scr =~
             "the warning of step `scr status`: ends on 2026-12-07, in 3 days (owner pay-scr status)"
  end

  @tag scenario: "verification/FR-9136/S2"
  test "the project's notice days bound the window, and the last day reads today",
       %{tmp_dir: root} do
    project(root, row("A.B", "2026-12-06"), ",\n    notice_days: 1")
    steps = [window("last", @today)]

    assert [%{item: "the warning of step `last`", days: 0}] =
             Endings.near(root, @today, steps: steps)

    assert Endings.text(hd(Endings.near(root, @today, steps: steps))) =~
             ": ends on 2026-12-04, today"
  end

  @tag scenario: "verification/FR-9137/S1"
  test "a run one day ahead fails a warning and a debt row that end today", %{tmp_dir: root} do
    project(root, row("A.B", "2026-12-04"))
    File.mkdir_p!(Path.join([root, "openspec", "changes", "pay-last"]))
    ahead = Date.add(Date.utc_today(), 1)

    assert Warns.today("1") == ahead
    assert Warns.today(nil) == Date.utc_today()
    assert Warns.today("0") == Date.utc_today()

    assert [%{status: :warned}] =
             Gates.run([window("last", @today)], Warns.option(:openspec_check, root, @today))

    assert [%{status: :failed, message: message}] =
             Gates.run(
               [window("last", @today)],
               Warns.option(:openspec_check, root, Date.add(@today, 1))
             )

    assert message =~ "ended on 2026-12-04"

    assert [] = for(f <- Debt.findings(root, @today, steps: []), f.blocking, do: f)

    assert [%{blocking: true, message: blocked}] =
             for(f <- Debt.findings(root, Date.add(@today, 1), steps: []), f.blocking, do: f)

    assert blocked =~ "ended on 2026-12-04"
  end
end
