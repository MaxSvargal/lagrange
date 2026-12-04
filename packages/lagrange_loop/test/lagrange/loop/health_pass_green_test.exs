defmodule Lagrange.Loop.HealthPassGreenTest do
  # protects: coding-loop/FR-1648 a mirror whose main is ahead of a green committed over
  # 24 h ago is one green:behind:REPO alert, aged by committer time; a green equal to main
  # never is; the two newest green-full rows of a repository both red are one
  # green:proofs:REPO alert; a passing proof resolves both.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}

  @t0 ~U[2026-11-28 09:00:00Z]

  setup %{dir: dir} do
    work = Path.join(dir, "work")
    mirror = Path.join(dir, "lagrange.git")
    File.mkdir_p!(work)
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(work, ["init", "-q", "-b", "main"])
    root = repo!(dir, %{})

    {:ok,
     work: work,
     mirror: mirror,
     root: root,
     stream: Path.join([dir, "verdicts", "stream.jsonl"]),
     log: Path.join(dir, "none.tsv")}
  end

  defp iso(at), do: DateTime.to_iso8601(at)

  defp commit!(work, name, committed) do
    env = [{"GIT_COMMITTER_DATE", iso(committed)}, {"GIT_AUTHOR_DATE", iso(@t0)}]

    git!(
      work,
      ~w(-c user.name=t -c user.email=t@example.org commit -q --allow-empty -m) ++ [name],
      env
    )

    git!(work, ["rev-parse", "HEAD"])
  end

  defp mirror!(ctx, green) do
    git!(ctx.mirror, ["fetch", "-q", ctx.work, "+main:main"])
    git!(ctx.mirror, ["update-ref", "refs/heads/green", green])
  end

  defp stream!(path, rows) do
    File.mkdir_p!(Path.dirname(path))

    lines =
      for {{repo, commit, status, exit}, i} <- Enum.with_index(rows) do
        JSON.encode!(%{
          "row" => "verdict",
          "id" => "green-full:#{commit}:#{i}",
          "repo" => repo,
          "gate" => "green-full",
          "commit" => commit,
          "status" => status,
          "exit" => exit,
          "failed" => if(status == "red", do: ["tier-#{i}"], else: []),
          "log" => "/home/loop/logs/prepush-#{commit}.log",
          "ended_at" => "2026-11-2#{i}T02:00:00Z"
        }) <> "\n"
      end

    File.write!(path, lines)
  end

  defp green(findings), do: Enum.filter(findings, &String.starts_with?(&1.key, "green:"))

  defp pass(ctx, opts \\ []) do
    HealthPass.run(
      ctx.root,
      [
        log: ctx.log,
        units: nil,
        now: @t0,
        config: [],
        mirrors: [ctx.mirror],
        verdicts: ctx.stream,
        channel: fn _ -> :ok end
      ] ++ opts
    )
  end

  defp alerts(ctx), do: for(i <- Inbox.items(ctx.root), i.kind == "alert", do: i.key)

  @tag scenario: "coding-loop/FR-1648/S1"
  test "a green eight days behind main is one alert naming its sha, age and count", ctx do
    old = commit!(ctx.work, "green", DateTime.add(@t0, -8 * 86_400))
    for n <- 1..40, do: commit!(ctx.work, "c#{n}", DateTime.add(@t0, -n * 60))
    mirror!(ctx, old)

    assert [finding] = green(pass(ctx).findings)
    assert finding.key == "green:behind:lagrange"
    assert finding.cause =~ String.slice(old, 0, 9)
    assert finding.cause =~ "8 days"
    assert finding.cause =~ "40 commits"
    assert "alert:green:behind:lagrange" in alerts(ctx)

    assert green(HealthPass.findings(log: ctx.log, now: @t0, mirrors: [ctx.mirror])) != []

    assert green(
             HealthPass.findings(
               log: ctx.log,
               now: @t0,
               mirrors: [ctx.mirror],
               limits: [green_age_hours: 9 * 24]
             )
           ) == []
  end

  @tag scenario: "coding-loop/FR-1648/S2"
  test "an old green equal to main is never found on age", ctx do
    tip = commit!(ctx.work, "tip", DateTime.add(@t0, -8 * 86_400))
    mirror!(ctx, tip)

    assert green(pass(ctx).findings) == []
  end

  @tag scenario: "coding-loop/FR-1648/S3"
  test "the two newest green-full rows of a repository red are one alert", ctx do
    stream!(ctx.stream, [
      {"lagrange", "aaaaaaaaa1", "green", 0},
      {"lagrange", "bbbbbbbbb2", "red", 1},
      {"resher", "rrrrrrrrr3", "green", 0},
      {"lagrange", "ccccccccc4", "red", 124}
    ])

    assert [finding] = green(pass(ctx).findings)
    assert finding.key == "green:proofs:lagrange"

    for part <-
          ~w(bbbbbbbbb ccccccccc tier-1 tier-3 prepush-bbbbbbbbb2.log prepush-ccccccccc4.log),
        do: assert(finding.cause =~ part)

    assert finding.cause =~ "exit 124"

    stream!(ctx.stream, [
      {"lagrange", "bbbbbbbbb2", "red", 1},
      {"lagrange", "ccccccccc4", "red", 1},
      {"lagrange", "ddddddddd5", "green", 0}
    ])

    assert green(pass(ctx).findings) == []

    stream!(ctx.stream, [
      {"lagrange", "aaaaaaaaa1", "green", 0},
      {"lagrange", "bbbbbbbbb2", "red", 1}
    ])

    assert green(pass(ctx).findings) == []
  end

  test "a stream that cannot be read is health:unread:verdicts", ctx do
    File.mkdir_p!(ctx.stream)

    assert [%{key: "health:unread:verdicts", evidence: evidence}] =
             Enum.filter(pass(ctx).findings, &(&1.key == "health:unread:verdicts"))

    assert evidence == ctx.stream
  end

  @tag scenario: "coding-loop/FR-1648/S4"
  test "a passing proof that moves green to main resolves both alerts", ctx do
    old = commit!(ctx.work, "green", DateTime.add(@t0, -3 * 86_400))
    tip = commit!(ctx.work, "tip", DateTime.add(@t0, -3600))
    mirror!(ctx, old)

    stream!(ctx.stream, [
      {"lagrange", "bbbbbbbbb2", "red", 1},
      {"lagrange", "ccccccccc4", "red", 1}
    ])

    first = pass(ctx)

    assert Enum.sort(Enum.filter(first.opened, &String.starts_with?(&1, "alert:green:"))) ==
             ["alert:green:behind:lagrange", "alert:green:proofs:lagrange"]

    stream!(ctx.stream, [
      {"lagrange", "bbbbbbbbb2", "red", 1},
      {"lagrange", "ccccccccc4", "red", 1},
      {"lagrange", tip, "green", 0}
    ])

    mirror!(ctx, tip)

    second = pass(ctx, now: DateTime.add(@t0, 120))

    assert Enum.filter(second.resolved, &String.starts_with?(&1, "alert:green:")) ==
             ["alert:green:behind:lagrange", "alert:green:proofs:lagrange"]

    refute Enum.any?(alerts(ctx), &String.starts_with?(&1, "alert:green:"))
  end
end
