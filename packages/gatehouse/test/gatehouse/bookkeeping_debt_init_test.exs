defmodule Gatehouse.BookkeepingDebtInitTest do
  # protects: the debt migration gives each debt row an owner and an end
  # date and leaves limit rows as they are (testing/FR-929, design D4).
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.{Debt, DebtInit}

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

  defp committed(root, files, on) do
    for {rel, body} <- [{".gatehouse.exs", @config} | files] do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    env = [{"GIT_AUTHOR_DATE", "#{on}T12:00:00Z"}, {"GIT_COMMITTER_DATE", "#{on}T12:00:00Z"}]
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {_, 0} = System.cmd("git", ["add", "-A"], cd: root)

    {_, 0} =
      System.cmd(
        "git",
        ["-c", "user.name=Ana", "-c", "user.email=ana@example.com", "commit", "-q", "-m", "rows"],
        cd: root,
        env: env
      )

    root
  end

  test "each debt row gains its owner and end date, and limit rows stay", %{tmp_dir: root} do
    rows = """
    # opt-outs
    app\tA.B\t1
    app\tA.C\t2  # owner: @bo until: 2027-03-01
    app\tA.D\t1  # change: add-x
    """

    ceiling = "pkg modules_over_400 3\n"

    committed(
      root,
      [{"baselines/opt_outs.tsv", rows}, {"complexity.ceiling", ceiling}],
      "2026-10-01"
    )

    assert DebtInit.write(root, @today) == ["baselines/opt_outs.tsv"]

    assert File.read!(Path.join(root, "baselines/opt_outs.tsv")) == """
           # opt-outs
           app\tA.B\t1  # owner: @ana until: 2026-12-30
           app\tA.C\t2  # owner: @bo until: 2027-03-01
           app\tA.D\t1  # change: add-x owner: add-x until: 2026-12-30
           """

    assert File.read!(Path.join(root, "complexity.ceiling")) == ceiling
    assert Debt.findings(root, @today) == []
    assert DebtInit.write(root, @today) == []
  end

  test "a row older than 60 days ends 30 days from today", %{tmp_dir: root} do
    committed(root, [{"baselines/opt_outs.tsv", "app\tA.B\t1\n"}], "2026-01-10")

    DebtInit.write(root, @today)

    assert File.read!(Path.join(root, "baselines/opt_outs.tsv")) ==
             "app\tA.B\t1  # owner: @ana until: 2026-12-05\n"
  end
end
