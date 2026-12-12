defmodule Gatehouse.BookkeepingDebtTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.Debt
  alias Gatehouse.{Complexity, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-05]

  @config """
  [
    bookkeeping: [
      kinds: [keyed: ["**/complexity.ceiling"], baseline: ["baselines/*.tsv"]],
      ratchets: [
        {"baselines/opt_outs.tsv", owner: "@ana", debt: true},
        {"**/complexity.ceiling", owner: "@ana", headroom: 0}
      ]
    ]
  ]
  """

  defp project(root, files, config \\ @config) do
    for {rel, body} <- [{".gatehouse.exs", config} | files] do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {_, 0} = System.cmd("git", ["add", "-A"], cd: root)
    root
  end

  defp debt(root, rows), do: project(root, [{"baselines/opt_outs.tsv", rows}])

  @tag subject: "testing/FR-929/S1"
  test "a debt row dated yesterday fails naming its owner; one dated tomorrow passes", %{
    tmp_dir: root
  } do
    debt(root, "# opt-outs\napp\tA.B\t1  # owner: @bo until: 2026-11-04\n")

    assert [finding] = Debt.findings(root, @today)
    assert finding.blocking
    assert finding.line == 2
    assert finding.message =~ "@bo"
    assert finding.message =~ "ended on 2026-11-04"

    debt(root, "# opt-outs\napp\tA.B\t1  # owner: @bo until: 2027-02-01\n")
    assert Debt.findings(root, @today) == []
  end

  @tag subject: "testing/FR-929/S2"
  test "a debt row without an owner fails naming the row", %{tmp_dir: root} do
    debt(root, "app\tA.B\t1  # until: 2027-02-01\napp\tA.C\t2\n")

    assert [first, second] = Debt.findings(root, @today)
    assert first.blocking and second.blocking
    assert first.message =~ "`app\tA.B` names no owner"
    assert second.message =~ "`app\tA.C` names no owner and no end date"
  end

  @tag subject: "testing/FR-929/S3"
  test "a limit row with no date passes", %{tmp_dir: root} do
    project(root, [{"packages/p/complexity.ceiling", "modules_over_400 3\n"}])
    assert Debt.findings(root, @today) == []
  end

  test "a tracked ratchet file with no entry fails", %{tmp_dir: root} do
    project(root, [{"baselines/other.tsv", "a\t1\n"}])

    assert [%{blocking: true, file: "baselines/other.tsv", message: message}] =
             Debt.findings(root, @today)

    assert message =~ "no `bookkeeping: [ratchets:]` entry"
  end

  test "a project with no ratchets table is not checked", %{tmp_dir: root} do
    File.write!(Path.join(root, ".gatehouse.exs"), "[]\n")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    assert Debt.findings(root, @today) == []
  end

  @tag subject: "testing/FR-059/S6"
  test "an expired debt row fails its step while a limit overflow is only reported", %{
    tmp_dir: root
  } do
    big =
      "defmodule Big do\n" <> Enum.map_join(1..410, "\n", &"  def f#{&1}, do: #{&1}") <> "\nend\n"

    project(root, [
      {"baselines/opt_outs.tsv", "app\tA.B\t1  # owner: @bo until: 2020-01-01\n"},
      {"packages/p/lib/big.ex", big},
      {"packages/p/complexity.ceiling", "modules_over_400 0\n"}
    ])

    assert {:failed, debt} = Gates.run_check(Debt, root)
    assert debt =~ "ended on 2020-01-01"

    assert {:ok, limit} = Gates.run_check(Complexity, root)
    assert limit =~ "modules_over_400 1 > 0"
  end

  @tag subject: "testing/FR-930/S3"
  test "a limit entry with neither headroom nor ratchet: :down fails", %{tmp_dir: root} do
    project(root, [{"packages/p/complexity.ceiling", "modules_over_400 1\n"}], """
    [
      bookkeeping: [
        kinds: [keyed: ["**/complexity.ceiling"]],
        ratchets: [{"**/complexity.ceiling", owner: "@ana"}]
      ]
    ]
    """)

    assert [finding] = Debt.findings(root, @today)
    assert finding.blocking
    assert finding.message =~ "neither `band:`, `headroom:` nor `ratchet: :down`"
  end

  defp rows(count, owner, date, prefix \\ "r"),
    do: for(i <- 1..count, do: "app\t#{prefix}#{i}\t1  # owner: #{owner} until: #{date}\n")

  defp in_days(days), do: Date.add(@today, days)

  @tag scenario: "testing/FR-1070/S1"
  test "each group of rows within 30 days is one warning naming its file, owner, date, rows and days",
       %{tmp_dir: root} do
    debt(root, Enum.join(rows(12, "@o", in_days(20), "o") ++ rows(3, "@p", in_days(25), "p")))

    assert [o, p] = Debt.findings(root, @today)
    refute o.blocking or p.blocking
    assert o.file == "baselines/opt_outs.tsv"
    assert o.message =~ "12 debt rows"
    assert o.message =~ "@o"
    assert o.message =~ "#{in_days(20)}"
    assert o.message =~ "in 20 days"
    assert p.message =~ "3 debt rows"
    assert p.message =~ "@p"
    assert p.message =~ "in 25 days"
  end

  @tag scenario: "testing/FR-1070/S2"
  test "rows 31 days out are not reported", %{tmp_dir: root} do
    debt(root, Enum.join(rows(5, "@o", in_days(31))))

    assert Debt.findings(root, @today) == []
  end

  @tag scenario: "testing/FR-1070/S3"
  test "a project's own warn_days window", %{tmp_dir: root} do
    config = String.replace(@config, "kinds:", "warn_days: 7,\n      kinds:")
    project(root, [{"baselines/opt_outs.tsv", Enum.join(rows(1, "@o", in_days(20)))}], config)

    assert Debt.findings(root, @today) == []
  end

  @cliff_config """
  [
    bookkeeping: [
      kinds: [baseline: ["baselines/*.tsv"]],
      ratchets: [{"baselines/*.tsv", owner: "@ana", debt: true}]
    ]
  ]
  """

  @tag scenario: "testing/FR-1071/S1"
  test "a date more than 200 rows share across files is one cliff finding", %{tmp_dir: root} do
    date = in_days(60)

    project(
      root,
      [
        {"baselines/a.tsv", Enum.join(rows(150, "@o", date))},
        {"baselines/b.tsv", Enum.join(rows(90, "@p", date))}
      ],
      @cliff_config
    )

    assert [cliff] = Debt.findings(root, @today)
    refute cliff.blocking
    assert cliff.message =~ "#{date}"
    assert cliff.message =~ "240 debt rows"
    assert cliff.message =~ "baselines/a.tsv 150"
    assert cliff.message =~ "baselines/b.tsv 90"
  end

  @tag scenario: "testing/FR-1071/S2"
  test "a spread schedule reports no cliff", %{tmp_dir: root} do
    project(
      root,
      [
        {"baselines/a.tsv", Enum.join(rows(150, "@o", in_days(60)))},
        {"baselines/b.tsv", Enum.join(rows(150, "@p", in_days(67)))}
      ],
      @cliff_config
    )

    assert Debt.findings(root, @today) == []
  end
end
