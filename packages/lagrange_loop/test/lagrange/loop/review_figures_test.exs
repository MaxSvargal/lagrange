defmodule Lagrange.Loop.ReviewFiguresTest do
  # protects: coding-loop/FR-1906, the daily review's lost-time figures, its ranked
  # findings matched to open drafts, its ready-to-approve items and its effect check
  # guards: a lease of a running loop counted as stale; a new draft without a metric committed
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, Inbox, Review}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Lease, Loop}

  @report "REVIEW.md"

  defp review(ctx, steps, extra) do
    script = ScriptedAgent.start(steps)

    result =
      Review.run(
        :daily,
        Keyword.merge(
          [
            root: ctx.root,
            dir: ctx.reviews,
            stream: Path.join(ctx.dir, "verdicts/stream.jsonl"),
            agent: ScriptedAgent,
            agent_opts: [script: script],
            pool: Accounts.pool(nil, config_dir: Path.join(ctx.dir, "account")),
            ps: fn -> "" end
          ],
          extra
        )
      )

    {result, ScriptedAgent.requests(script)}
  end

  defp at!(loop, inserted, finished \\ nil) do
    Lagrange.Loop.Repo.query!(
      "UPDATE loops SET inserted_at = $1, finished_at = $2 WHERE id = $3",
      [
        inserted,
        finished,
        Ecto.UUID.dump!(loop.id)
      ]
    )

    loop
  end

  defp draft_files(id, metric) do
    dir = "openspec/changes/#{id}/"

    %{
      (dir <> ".openspec.yaml") =>
        "schema: lagrange\nblast_radius: contained\nstatus: draft\nlevel: process\n",
      (dir <> "proposal.md") =>
        "## Why\n\nThe daily review measured it.\n\n## What Changes\n\n- Remove the cause.\n" <>
          metric,
      (dir <> "design.md") => "## Context\n\nA fixture.\n\n## Open Questions\n\nNone.\n",
      (dir <> "tasks.md") => "## 1. Work\n\n- [ ] 1.1 Do it {tokens: 1000}\n"
    }
  end

  @tag scenario: "coding-loop/FR-1906/S4"
  test "coding-loop/FR-1906/S4 the daily figures name the loop repository's lost time", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    ago = &DateTime.add(now, -&1 * 60)

    for change <- ["a", "b"] do
      Loop
      |> Ash.create!(%{repo_root: root, changes: [change], base: "main"}, action: :refused)
      |> at!(ago.(326))
    end

    running =
      Loop
      |> Ash.create!(%{repo_root: root, changes: ["a"], base: "main"}, action: :start)
      |> at!(ago.(50))

    held =
      Loop
      |> Ash.create!(%{repo_root: root, changes: ["g"], base: "main"}, action: :start)
      |> at!(ago.(30))

    ended =
      Loop
      |> Ash.create!(%{repo_root: root, changes: ["m"], base: "main", locks: ["migration"]},
        action: :start
      )
      |> at!(ago.(600), ago.(360))

    Lagrange.Loop.Repo.query!("UPDATE loops SET outcome = 'converged' WHERE id = $1", [
      Ecto.UUID.dump!(ended.id)
    ])

    [host, boot, _pid] = String.split(Lease.holder(), "/")

    Lagrange.Loop.Repo.query!("UPDATE loop_leases SET holder = $1 WHERE loop_id = $2", [
      "#{host}/#{boot}/4194399",
      Ecto.UUID.dump!(held.id)
    ])

    assert Enum.sort(for l <- Ash.read!(Lease), l.repo_root == root, do: {l.change, l.loop_id}) ==
             [{"a", running.id}, {"g", held.id}, {"m", ended.id}]

    for task <- ["1.1", "1.2"],
        do:
          Ash.create!(Event, %{repo_root: root, kind: "closed", data: %{"task" => task}},
            action: :record
          )

    seat = Path.join(dir, "seats/lagrange-4")
    File.mkdir_p!(Path.join(seat, ".git"))
    File.write!(Path.join(seat, ".git/index.lock"), "")
    File.touch!(Path.join(seat, ".git/index.lock"), DateTime.to_unix(now) - 17 * 3600)

    ps = fn ->
      "  4140 git push --porcelain ssh://130/srv/git/x.git +refs/heads/*:refs/heads/*\n" <>
        "    12 git push --porcelain ssh://130/srv/git/y.git\n   900 vim notes\n"
    end

    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}

    {_r, [request]} =
      review(ctx, [%{write: %{@report => "- figures\n"}}],
        now: now,
        config: [vitals: [tasks_per_day: 10]],
        seats: [seat],
        ps: ps
      )

    prompt = request.prompt
    assert prompt =~ "- idle_minutes: 276 "
    assert prompt =~ "- refused_not_retried: 1 "
    assert prompt =~ "- stale_leases: 2 "
    assert prompt =~ ~r/- stale lease: m of loop \w+ \(its loop ended converged\), age \d+ min/
    assert prompt =~ ~r/- stale lease: g of loop \w+ \(its holder is gone\), age \d+ min/
    refute prompt =~ "- stale lease: a "
    assert prompt =~ "- migration_lock_minutes: 240 "
    assert prompt =~ ~r/- migration lock: loop \w+ \(m\) 240 min/
    assert prompt =~ "- ticked tasks: 2 of 10 a day"
    assert prompt =~ "- seats_refusing: 1 "
    assert prompt =~ "lagrange-4/.git/index.lock, 1020 min old"
    assert prompt =~ "- hung_forward_pushes: 1 "
    assert prompt =~ "- hung forward push: 69 min"

    date = Date.to_iso8601(DateTime.to_date(now))
    figures = JSON.decode!(File.read!(Path.join(ctx.reviews, "daily/#{date}.json")))

    assert Map.take(
             figures,
             ~w(idle_minutes refused_not_retried stale_leases migration_lock_minutes
             ticked_tasks tasks_target seats_refusing hung_forward_pushes)
           ) == %{
             "idle_minutes" => 276,
             "refused_not_retried" => 1,
             "stale_leases" => 2,
             "migration_lock_minutes" => 240,
             "ticked_tasks" => 2,
             "tasks_target" => 10,
             "seats_refusing" => 1,
             "hung_forward_pushes" => 1
           }
  end

  @tag scenario: "coding-loop/FR-1906/S5"
  test "coding-loop/FR-1906/S5 a finding extends its open draft or writes a measured one", %{
    dir: dir
  } do
    open = %{
      "openspec/changes/fix-idle/proposal.md" =>
        "## Why\n\nIdle loops.\n\n## Metric\n\n- review:idle-loops\n- Owner: orchestrator\n- Target: 0 idle minutes a day\n",
      "openspec/changes/fix-idle/design.md" => "## Evidence\n\n1. The first day.\n"
    }

    root = repo!(dir, %{"fix-idle" => %{meta: "status: draft\n"}}, files: open)
    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}

    measured =
      "\n## Metric\n\n- review:stale-leases\n- Owner: steward\n- Target: no stale lease\n"

    writes =
      Map.merge(draft_files("stale-leases", measured), draft_files("no-metric", ""))
      |> Map.merge(%{
        @report => "- idle_minutes: 276\n",
        "openspec/changes/fix-idle/design.md" =>
          "## Evidence\n\n1. The first day.\n2. 276 idle minutes on 2026-12-12.\n"
      })

    {r, [request]} =
      review(ctx, [%{write: writes}],
        now: ~U[2026-12-12 05:30:00Z],
        figures: %{"idle_minutes" => 276, "stale_leases" => 2, "stale_lease_minutes" => 100}
      )

    assert request.prompt =~
             "- review:idle-loops: 276 minutes lost; open draft fix-idle: extend its `## Evidence`\n" <>
               "- review:stale-leases: 100 minutes lost; no open draft names it"

    assert r.extended == ["fix-idle"]
    assert r.drafts == ["stale-leases"]

    assert {"openspec/changes/no-metric/proposal.md", "the new change no-metric has no ## Metric"} in r.refused

    assert git!(root, ["show", "#{r.branch}:openspec/changes/fix-idle/design.md"]) =~
             "276 idle minutes"

    refute git!(root, ["ls-tree", "-r", "--name-only", r.branch]) =~ "no-metric"

    text = File.read!(r.report)

    assert text =~
             "## Top five\n\n" <>
               "1. review:idle-loops: 276 minutes lost; draft fix-idle; owner orchestrator; expected effect 0 idle minutes a day\n" <>
               "2. review:stale-leases: 100 minutes lost; draft stale-leases; owner steward; expected effect no stale lease\n"

    assert String.ends_with?(text, "expected effect no stale lease\n")
  end

  @tag scenario: "coding-loop/FR-1906/S6"
  test "coding-loop/FR-1906/S6 a draft that needs no person is ready to approve", %{dir: dir} do
    root = repo!(dir, %{}, openspec: ~s([validate: ["true"]]))
    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}
    metric = "\n## Metric\n\n- review:idle-loops\n- Owner: orchestrator\n"
    writes = Map.put(draft_files("ready-one", metric), @report, "- figures\n")

    {r, _} = review(ctx, [%{write: writes}], now: ~U[2026-12-12 05:30:00Z], figures: %{})

    assert r.drafts == ["ready-one"]

    assert [item] =
             for(i <- Inbox.rows(Repository.name(root)), i.kind == "process", do: i)

    assert item.addressee == "orchestrator"
    assert item.key == "review-ready:ready-one"
    assert item.reason =~ "ready to approve"
  end

  @tag scenario: "coding-loop/FR-1906/S7"
  test "coding-loop/FR-1906/S7 a landed improvement is measured again", %{dir: dir} do
    archived = %{
      "openspec/changes/archive/2026-12-11-retry-refused-loops/proposal.md" => "# landed\n"
    }

    root = repo!(dir, %{}, files: archived)
    ctx = %{dir: dir, root: root, reviews: Path.join(dir, "_loop/reviews")}
    daily = Path.join(ctx.reviews, "daily")
    File.mkdir_p!(daily)

    File.write!(Path.join(daily, "2026-12-11.md"), """
    - figures

    ## Top five

    1. review:idle-loops: 276 minutes lost; draft retry-refused-loops; owner orchestrator; expected effect 0
    """)

    {r, [request]} =
      review(ctx, [%{write: %{@report => "- figures\n"}}],
        now: ~U[2026-12-12 05:30:00Z],
        figures: %{"idle_minutes" => 276}
      )

    line =
      "- effect of retry-refused-loops: missed, review:idle-loops 276 against 276 on 2026-12-11"

    assert request.prompt =~ line
    assert File.read!(r.report) =~ "## Effects\n\n" <> line
  end
end
