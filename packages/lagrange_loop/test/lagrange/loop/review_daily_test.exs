defmodule Lagrange.Loop.ReviewDailyTest do
  # protects: coding-loop/FR-1906, the daily review's report, its draft cap,
  # its refusal of approved edits and the missed-review alert
  # guards: a review that commits every file its session wrote
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HealthPass, Inbox, Review, Verdicts}
  alias Lagrange.Loop.Review.Figures
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-12-12 05:30:00Z]

  defp draft(id, metric \\ true) do
    dir = "openspec/changes/#{id}/"

    %{
      (dir <> ".openspec.yaml") => "schema: lagrange\nstatus: draft\nlevel: process\n",
      (dir <> "proposal.md") =>
        "# #{id}\n\n## Why\n\nThe report says so.\n" <>
          if(metric, do: "\n## Metric\n\n- review:#{id}\n- Owner: orchestrator\n", else: "")
    }
  end

  defp review(ctx, steps, extra \\ []) do
    script = ScriptedAgent.start(steps)

    result =
      Review.run(
        :daily,
        Keyword.merge(
          [
            root: ctx.root,
            dir: ctx.reviews,
            now: @now,
            stream: ctx.stream,
            agent: ScriptedAgent,
            agent_opts: [script: script],
            pool: Accounts.pool(nil, config_dir: Path.join(ctx.dir, "account"))
          ],
          extra
        )
      )

    {result, ScriptedAgent.requests(script)}
  end

  setup %{dir: dir} do
    root = repo!(dir, %{"approved-one" => %{meta: "status: approved\n"}})

    %{
      dir: dir,
      root: root,
      reviews: Path.join(dir, "_loop/reviews"),
      stream: Path.join(dir, "verdicts/stream.jsonl")
    }
  end

  @tag scenario: "coding-loop/FR-1906/S1"
  test "coding-loop/FR-1906/S1 a daily review writes its report and at most two drafts", ctx do
    for {wall, hit} <- [{60_000, true}, {120_000, false}, {90_000, true}] do
      Ash.create!(
        Event,
        %{
          repo_root: ctx.root,
          kind: "prepared",
          data: %{"wall_ms" => wall, "hit" => hit, "source" => "slot"}
        },
        action: :record
      )
    end

    for {id, status, failed} <- [{"v1", "green", []}, {"v2", "red", ["format"]}] do
      :ok =
        Verdicts.append(ctx.stream, %{
          "row" => "verdict",
          "id" => id,
          "repo" => "product",
          "status" => status,
          "failed" => failed,
          "at" => "2026-12-12T01:00:00Z"
        })
    end

    report = Enum.map_join(Figures.names(), "\n", &"- #{&1}: see the prompt") <> "\n"

    {r, [request]} =
      review(ctx, [
        %{
          write:
            Map.merge(
              %{"REVIEW.md" => report},
              Map.merge(draft("a"), Map.merge(draft("b"), draft("c")))
            )
        }
      ])

    assert request.prompt =~ "- prepare_median_s: 90.0 (day before no source"
    assert request.prompt =~ "- warm_hit_rate: 67"
    assert request.prompt =~ "- red_share: format 50"
    assert request.prompt =~ "- tokens_per_landed_task: no source"

    path = Path.join(ctx.reviews, "daily/2026-12-12.md")
    assert r.report == path
    text = File.read!(path)
    for name <- Figures.names(), do: assert(text =~ name)

    assert r.branch == "review/daily-2026-12-12"
    assert r.drafts == ["a", "b"]
    on_branch = git!(ctx.root, ["ls-tree", "-r", "--name-only", r.branch])
    assert on_branch =~ "openspec/changes/a/proposal.md"
    assert on_branch =~ "openspec/changes/b/proposal.md"
    refute on_branch =~ "openspec/changes/c/"

    assert git!(ctx.root, ["show", "#{r.branch}:openspec/changes/a/.openspec.yaml"]) =~
             "status: draft"

    assert [item] = for(i <- Inbox.rows(Repository.name(ctx.root)), i.kind == "review", do: i)
    assert item.addressee == "orchestrator"
    assert item.reason =~ path
    assert item.reason =~ r.branch
    assert item.reason =~ "openspec/changes/c/proposal.md (over the cap of 2 drafts)"
  end

  @tag scenario: "coding-loop/FR-1906/S2"
  test "coding-loop/FR-1906/S2 an edit of an approved change is not committed", ctx do
    edit = %{"openspec/changes/approved-one/proposal.md" => "# rewritten\n"}

    {r, _} =
      review(ctx, [
        %{write: Map.merge(%{"REVIEW.md" => "- figures\n"}, Map.merge(edit, draft("a")))}
      ])

    assert r.drafts == ["a"]

    assert {"openspec/changes/approved-one/proposal.md", "edits the approved change approved-one"} in r.refused

    committed = git!(ctx.root, ["show", "#{r.branch}:openspec/changes/approved-one/proposal.md"])
    assert committed =~ "# approved-one"
    refute committed =~ "rewritten"

    [item] = for i <- Inbox.rows(Repository.name(ctx.root)), i.kind == "review", do: i

    assert item.reason =~
             "openspec/changes/approved-one/proposal.md (edits the approved change approved-one)"
  end

  test "a review without a report names why in its item, and one item stands for the misses",
       ctx do
    refused = %{refused: "every account is held until 14:00"}
    assert {%{report: nil, why: why}, _} = review(ctx, [refused])
    assert why =~ "every account is held until 14:00"

    next = DateTime.add(@now, 1, :day)
    assert {%{report: nil, why: why}, _} = review(ctx, [%{write: %{}}], now: next)
    assert why == "the session ended and wrote no REVIEW.md"

    assert [item] = for(i <- Inbox.rows(Repository.name(ctx.root)), i.kind == "review", do: i)
    assert item.key == "review:daily:2026-12-13"
    assert item.reason =~ "report not written: " <> why
  end

  test "an earlier review whose report waits for a reader keeps its item", ctx do
    {%{report: path}, _} = review(ctx, [%{write: %{"REVIEW.md" => "- figures\n"}}])
    {%{report: nil}, _} = review(ctx, [%{exit: 1}], now: DateTime.add(@now, 1, :day))

    assert [%{data: %{"report" => ^path}}, %{data: %{"report" => nil}}] =
             Repository.name(ctx.root)
             |> Inbox.rows()
             |> Enum.filter(&(&1.kind == "review"))
             |> Enum.sort_by(& &1.key)
  end

  @tag scenario: "coding-loop/FR-1906/S3"
  test "coding-loop/FR-1906/S3 a missed daily review alerts", ctx do
    daily = Path.join(ctx.reviews, "daily")
    File.mkdir_p!(daily)
    old = Path.join(daily, "2026-12-10.md")
    File.write!(old, "- figures\n")
    File.touch!(old, DateTime.to_unix(@now) - 27 * 3600)
    File.touch!(daily, DateTime.to_unix(@now))

    assert [%{key: "review:missed:daily"}] = HealthPass.Reviews.findings(ctx.reviews, @now)

    File.write!(Path.join(daily, "2026-12-12.md"), "- figures\n")
    File.touch!(Path.join(daily, "2026-12-12.md"), DateTime.to_unix(@now) - 60)
    assert HealthPass.Reviews.findings(ctx.reviews, @now) == []
  end
end
