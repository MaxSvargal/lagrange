defmodule NameAWarningBeforeItsEndTest do
  # protects: coding-loop/FR-2240 each debt row group and step warning that
  # ends within its notice days is one `ending:` alert of the health pass and
  # one direction to pay it, opened once. Plain ExUnit over the loop case:
  # the pass reads files and the loop store, with no resource the kit's
  # rungs declare.
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.Step
  alias Lagrange.Loop.{Direction, HealthPass, Inbox}

  @now ~U[2026-12-04 09:00:00Z]

  setup %{dir: dir} do
    root = repo!(dir, %{})
    path = Path.join(root, ".gatehouse.exs")

    bookkeeping = """
    [
      bookkeeping: [
        kinds: [baseline: ["baselines/*.tsv"]],
        ratchets: [{"baselines/opt_outs.tsv", owner: "@ana", debt: true}]
      ],
    """

    File.write!(path, String.replace(File.read!(path), ~r/\A\[\n/, bookkeeping))

    write!(
      root,
      "baselines/opt_outs.tsv",
      "app\tA.B\t1  # owner: @bo until: 2026-12-06\napp\tA.C\t1  # owner: @bo until: 2027-01-30\n"
    )

    git!(root, ["add", "-A"])
    {:ok, root: root, repo: HealthPass.repository(root), log: Path.join(dir, "decisions.tsv")}
  end

  defp window(name, until),
    do: %Step{
      name: name,
      run: fn _ -> :ok end,
      fix: {:edit, "x"},
      warns: [change: "pay-it", until: until]
    }

  defp pass(ctx, steps),
    do:
      HealthPass.run(ctx.root,
        log: ctx.log,
        units: nil,
        verdicts: nil,
        main: ctx.root,
        now: @now,
        endings: [steps: steps]
      )

  defp alerts(ctx),
    do: for(i <- Inbox.rows(ctx.repo), String.starts_with?(i.key, "alert:ending:"), do: i)

  @tag scenario: "coding-loop/FR-2240/S1"
  test "a debt row and a warning near their end are alerts naming item, date and owner, each with one direction",
       ctx do
    steps = [window("scr status", ~D[2026-12-07]), window("far", ~D[2026-12-31])]
    first = pass(ctx, steps)

    assert [debt, scr] = Enum.sort_by(alerts(ctx), & &1.key)
    assert debt.reason =~ "1 debt row of `baselines/opt_outs.tsv` (`app\tA.B`)"
    assert debt.reason =~ ": ends on 2026-12-06, in 2 days (owner @bo)"
    assert debt.evidence == "baselines/opt_outs.tsv"

    assert scr.reason =~
             "the warning of step `scr status`: ends on 2026-12-07, in 3 days (owner pay-it)"

    assert length(first.opened) >= 2

    directions = Direction.list(ctx.root)

    assert Enum.sort(Enum.map(directions, & &1.data["source"])) ==
             Enum.sort(Enum.map([debt, scr], &String.replace_prefix(&1.key, "alert:", "")))

    assert Enum.all?(directions, &(&1.data["tool"] == "health-pass"))

    pass(ctx, steps)
    assert length(Direction.list(ctx.root)) == 2
    assert length(alerts(ctx)) == 2
  end

  @tag scenario: "coding-loop/FR-2240/S2"
  test "an ending past its notice days is no alert and no direction, and a paid one resolves",
       ctx do
    pass(ctx, [window("scr status", ~D[2026-12-07])])
    assert length(alerts(ctx)) == 2

    write!(ctx.root, "baselines/opt_outs.tsv", "app\tA.C\t1  # owner: @bo until: 2027-01-30\n")
    second = pass(ctx, [window("far", ~D[2026-12-08])])

    assert alerts(ctx) == []
    assert length(second.resolved) == 2
    assert length(Direction.list(ctx.root)) == 2
  end
end
