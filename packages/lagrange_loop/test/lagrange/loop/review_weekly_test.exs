defmodule Lagrange.Loop.ReviewWeeklyTest do
  # protects: coding-loop/FR-1907, the weekly review's sections, its draft cap,
  # the missed-review alert and the nearest debt rows
  # guards: weekly drafts capped at the daily cap; the farthest debt rows named
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HealthPass, Review}

  @now ~U[2026-12-14 06:00:00Z]
  @report "REVIEW.md"

  defp review(ctx, steps) do
    script = ScriptedAgent.start(steps)

    result =
      Review.run(:weekly,
        root: ctx.root,
        dir: ctx.reviews,
        now: @now,
        agent: ScriptedAgent,
        agent_opts: [script: script],
        pool: Accounts.pool(nil, config_dir: Path.join(ctx.dir, "account"))
      )

    {result, ScriptedAgent.requests(script)}
  end

  defp draft(id) do
    dir = "openspec/changes/#{id}/"

    %{
      (dir <> ".openspec.yaml") => "schema: lagrange\nstatus: draft\nlevel: process\n",
      (dir <> "proposal.md") => "## Why\n\nThe week says so.\n\n## Metric\n\n- review:#{id}\n"
    }
  end

  @sections "## Architecture\n\nFine.\n\n## Tests\n\nStand-ins grew.\n\n## Process\n\nSlow lanes.\n"

  @tag scenario: "coding-loop/FR-1907/S2"
  test "coding-loop/FR-1907/S2 a weekly review writes three sections and at most three drafts", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}
    daily = Path.join(ctx.reviews, "daily")
    File.mkdir_p!(daily)

    for d <- 7..13,
        do:
          File.write!(
            Path.join(daily, "2026-12-#{String.pad_leading("#{d}", 2, "0")}.md"),
            "- idle_minutes: #{d}\n"
          )

    writes = Enum.reduce(~w(w1 w2 w3 w4), %{@report => @sections}, &Map.merge(&2, draft(&1)))
    {r, [request]} = review(ctx, [%{write: writes}])

    for d <- 7..13, do: assert(request.prompt =~ "- idle_minutes: #{d}")
    assert request.prompt =~ "package\tfiles\tstand_in\treal\treal_boundary"

    text = File.read!(Path.join(ctx.reviews, "weekly/2026-12-14.md"))
    for s <- ["Architecture", "Tests", "Process"], do: assert(text =~ "## #{s}\n")

    assert r.branch == "review/weekly-2026-12-14"
    assert r.drafts == ["w1", "w2", "w3"]
    assert {"openspec/changes/w4/proposal.md", "over the cap of 3 drafts"} in r.refused
    refute git!(root, ["ls-tree", "-r", "--name-only", r.branch]) =~ "changes/w4/"
  end

  @tag scenario: "coding-loop/FR-1907/S3"
  test "coding-loop/FR-1907/S3 a missed weekly review alerts", %{dir: dir} do
    weekly = Path.join(dir, "reviews/weekly")
    File.mkdir_p!(weekly)
    old = Path.join(weekly, "2026-12-05.md")
    File.write!(old, @sections)
    File.touch!(old, DateTime.to_unix(@now) - 9 * 86_400)

    assert [%{key: "review:missed:weekly"}] =
             HealthPass.Reviews.findings(Path.join(dir, "reviews"), @now)
  end

  @tag scenario: "coding-loop/FR-1907/S4"
  test "coding-loop/FR-1907/S4 the weekly review names the nearest debt", %{dir: dir} do
    dates = ~w(2027-01-20 2026-12-20 2027-03-01 2026-12-28 2027-02-10 2027-01-05)

    rows =
      for {date, n} <- Enum.with_index(dates, 1),
          into: %{},
          do: {"baselines/d#{n}.tsv", "app\tA.#{n}\t1  # owner: @ana until: #{date}\n"}

    ratchets =
      Enum.map_join(1..6, ",\n", &~s(      {"baselines/d#{&1}.tsv", owner: "@ana", debt: true}))

    config = """
    [
      extensions: [Lagrange.Loop.Config],
      loop: [],
      bookkeeping: [
        kinds: [baseline: ["baselines/*.tsv"]],
        ratchets: [
    #{ratchets}
        ]
      ]
    ]
    """

    pays = %{"openspec/changes/pay-d4/proposal.md" => "## Why\n\nPay `baselines/d4.tsv`.\n"}
    root = repo!(dir, %{"pay-d4" => %{meta: "status: draft\n"}}, files: Map.merge(rows, pays))
    write!(root, ".gatehouse.exs", config)
    git!(root, ["commit", "-qam", "debt rows"])

    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}
    {r, [request]} = review(ctx, [%{write: %{@report => @sections}}])

    expected = [
      {"2026-12-20 (6 days)", "d2", "none"},
      {"2026-12-28 (14 days)", "d4", "draft pay-d4"},
      {"2027-01-05 (22 days)", "d6", "none"},
      {"2027-01-20 (37 days)", "d1", "none"},
      {"2027-02-10 (58 days)", "d5", "none"}
    ]

    [_, after_heading] = String.split(request.prompt, "The five nearest debt rows:\n", parts: 2)
    lines = after_heading |> String.split("\n") |> Enum.take(5)

    for {{due, file, pays}, line} <- Enum.zip(expected, lines) do
      assert line =~
               ~r/^- #{Regex.escape(due)}: .*`baselines\/#{file}\.tsv`.*, owner @ana; paid by #{pays}$/
    end

    refute request.prompt =~ "d3.tsv"

    text = File.read!(r.report)
    assert text =~ "## Process\n\n### Nearest debt\n\n" <> Enum.join(lines, "\n")
  end
end
