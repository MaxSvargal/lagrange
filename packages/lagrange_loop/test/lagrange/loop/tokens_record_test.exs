defmodule Lagrange.Loop.TokensRecordTest do
  # protects: coding-loop/FR-2107 `metrics --tokens` over the loop database;
  # coding-loop/FR-2110 the run-out, cache-read and per-task health findings and
  # their absence; coding-loop/FR-2111 one `tokens_day` row a day and a brief
  # line stable within the hour.
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "changes the process working directory and captures the standard error of the whole VM"

  alias Lagrange.Loop.{HealthPass, Repo, Tokens}
  alias Lagrange.Loop.Store.{Event, Hold, Loop, TaskRun}

  @now ~U[2026-12-06 12:00:00Z]

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), log: Path.join(dir, "decisions.tsv")}
  end

  defp at(hour, minute \\ 0, day \\ 0),
    do: DateTime.add(~U[2026-12-06 00:00:00Z], day * 86_400 + hour * 3600 + minute * 60)

  defp event!(root, kind, at, data, change \\ "c") do
    e =
      Ash.create!(Event, %{repo_root: root, change: change, kind: kind, data: data},
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  defp turn!(root, at, account, data) do
    event!(
      root,
      "turn",
      at,
      Map.merge(
        %{
          "account" => account,
          "role" => "coder",
          "model" => "opus",
          "task" => "1.1",
          "calls" => 1
        },
        data
      )
    )
  end

  defp hold!(account, at, until) do
    h =
      Ash.create!(
        Hold,
        %{
          target: "limit:" <> account,
          reason: "rate_limit refused on #{account}",
          by: "loop",
          lifts: "itself at " <> DateTime.to_iso8601(until)
        },
        action: :place
      )

    Repo.query!("update holds set inserted_at = $1 where id = $2", [
      at,
      Ecto.UUID.dump!(h.id)
    ])
  end

  defp running!(root) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    Ash.create!(
      TaskRun,
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/1"},
      action: :start
    )
  end

  # Account A learned 1,000,000 a window yesterday and burns 200,000 an hour in a
  # window that resets at 15:30; the last hour holds the 11:30 turn.
  defp window!(root, last_hour) do
    for h <- 1..4, do: turn!(root, at(h, 30, -1), "A", %{"weighted" => 250_000})
    hold!("A", at(5, 0, -1), at(6, 0, -1))
    turn!(root, at(10, 45), "A", %{"weighted" => 200_000})

    reading = %{
      "window" => "five_hour",
      "status" => "allowed",
      "utilization" => 0.05,
      "resets_at" => DateTime.to_unix(at(15, 30))
    }

    turn!(
      root,
      at(11, 30),
      "A",
      Map.merge(%{"weighted" => 200_000, "readings" => [reading]}, last_hour)
    )
  end

  defp tasks!(root, today, yesterday) do
    turn!(root, at(1), "C", %{"weighted" => today})
    turn!(root, at(8, 0, -1), "C", %{"weighted" => yesterday})
    for h <- [2, 3, 4], do: event!(root, "closed", at(h), %{})
    for h <- [9, 10, 11], do: event!(root, "closed", at(h, 0, -1), %{})
  end

  defp keys(ctx) do
    [log: ctx.log, units: nil, now: @now]
    |> HealthPass.findings()
    |> Enum.map(& &1.key)
    |> Enum.filter(&String.starts_with?(&1, "tokens:"))
    |> Enum.sort()
  end

  @tag scenario: "coding-loop/FR-2110/S1"
  test "run-out, cache-read share and tokens per task each alert", ctx do
    window!(ctx.root, %{"calls" => 12, "cache_creation" => 2000, "cache_read" => 8000})
    # 3.0 M over 3 closed tasks today, 2.1 M over 3 yesterday (with the 1 M of A's window).
    tasks!(ctx.root, 2_600_000, 1_100_000)
    running!(ctx.root)

    assert keys(ctx) == ["tokens:cache-read", "tokens:per-task", "tokens:runout:A:five_hour"]

    findings = Tokens.findings(now: @now)
    runout = Enum.find(findings, &(&1.key == "tokens:runout:A:five_hour"))
    assert runout.cause =~ "2026-12-06T15:00:00Z"
    assert runout.cause =~ "used 400000 of a learned 1000000"
    assert Enum.find(findings, &(&1.key == "tokens:cache-read")).cause =~ "80.0% over 12 calls"

    assert Enum.find(findings, &(&1.key == "tokens:per-task")).cause =~
             "from 700000 to 1000000"
  end

  @tag scenario: "coding-loop/FR-2110/S2"
  test "no running task, too few calls and a 20% rise alert on nothing", ctx do
    window!(ctx.root, %{"calls" => 9, "cache_creation" => 5000, "cache_read" => 5000})
    tasks!(ctx.root, 2_120_000, 1_100_000)

    assert keys(ctx) == []
  end

  @tag scenario: "coding-loop/FR-2111/S1"
  test "the health pass records one tokens_day row for yesterday", ctx do
    window!(ctx.root, %{})
    run = fn -> HealthPass.run(ctx.root, log: ctx.log, units: nil, now: @now) end
    run.()
    run.()

    assert [row] = for(e <- Ash.read!(Event), e.kind == "tokens_day", do: e.data)
    assert row["day"] == "2026-12-05"
    assert {row["turns"], row["weighted"], row["hits"]} == {4, 1_000_000, 1}
    assert row["held_minutes"] == 60
  end

  @tag scenario: "coding-loop/FR-2111/S2"
  test "the brief's token line holds within the hour", ctx do
    window!(ctx.root, %{"calls" => 4, "cache_creation" => 100, "cache_read" => 900})
    line = Tokens.brief_line(~U[2026-12-06 12:05:00Z])

    assert line == Tokens.brief_line(~U[2026-12-06 12:55:00Z])
    assert line =~ "tokens 24h: calls 5"
    assert line =~ "cache read 90.0%"
    assert line =~ "run-out: A five_hour at 2026-12-06T15:00:00Z before 2026-12-06T15:30:00Z"
    assert Lagrange.Loop.Orchestrator.brief(ctx.root, base: "main").body =~ "tokens 24h:"
  end

  @tag scenario: "coding-loop/FR-2107/S2"
  test "metrics --tokens prints the report; --json one object", ctx do
    now = DateTime.utc_now()

    at =
      Enum.max(
        [DateTime.add(now, -60), %{now | hour: 0, minute: 0, second: 0, microsecond: {0, 6}}],
        DateTime
      )

    turn!(ctx.root, at, "A", %{"weighted" => 900, "cache_read" => 90, "input" => 10})
    turn!(ctx.root, at, "B", %{"weighted" => 100, "usage_reported" => false})
    event!(ctx.root, "closed", at, %{})
    hold!("A", DateTime.add(at, -3600), DateTime.add(at, -1800))

    LagrangeTestKit.Shell.capture()

    File.cd!(ctx.root, fn ->
      Mix.Tasks.Lagrange.Loop.run(["metrics", "--tokens", "--days", "2"])
    end)

    lines = said()

    assert Enum.any?(lines, &(&1 =~ ~r/  A  coder  opus  turns 1  calls 1 .* read share 90.0%/))
    assert Enum.any?(lines, &(&1 =~ "no usage 1"))
    assert Enum.any?(lines, &(&1 =~ "per closed task 1000 (1)"))
    assert Enum.any?(lines, &(&1 =~ ~r/^window A five_hour  hits 1  held 30 min/))
    assert Enum.any?(lines, &(&1 =~ ~r/^top 900 /))

    File.cd!(ctx.root, fn ->
      Mix.Tasks.Lagrange.Loop.run(["metrics", "--tokens", "--days", "2", "--json"])
    end)

    assert [json] = Enum.take(said(), -1)

    assert ~w(affinity breaks days gaps rows tiers top windows) ==
             json |> JSON.decode!() |> Map.keys() |> Enum.sort()
  end

  defp said do
    receive do
      {:mix_shell, :info, [text]} -> [text | said()]
    after
      0 -> []
    end
  end
end
