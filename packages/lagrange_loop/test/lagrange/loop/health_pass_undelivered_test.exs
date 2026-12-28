defmodule Lagrange.Loop.HealthPassUndeliveredTest do
  # protects: coding-loop/FR-2155 a decided ask whose delivery never started is one
  # alert per repository, which names the count, the oldest run and its watch.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.{Delivery, HealthPass}

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), log: Path.join(dir, "decisions.tsv")}
  end

  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60)

  defp late(ctx, now) do
    findings = HealthPass.findings(log: ctx.log, units: nil, now: now)
    for f <- findings, String.starts_with?(f.key, "answer:"), do: f
  end

  @tag scenario: "coding-loop/FR-2155/S1"
  test "answers of a repository with no watch are one finding once they are old", ctx do
    oldest = answered!(ctx.root, "a")
    answered!(ctx.root, "b")

    Lagrange.Loop.Repo.query!("UPDATE items SET inserted_at = $1", [later(-60)])

    assert late(ctx, later(14)) == []
    assert [finding] = late(ctx, later(20))
    assert finding.key == "answer:undelivered:" <> ctx.root
    assert finding.cause =~ "2 answers wait over 15 min"
    assert finding.cause =~ "oldest #{String.slice(oldest.id, 0, 8)} a 1.1"
    assert finding.cause =~ "no watch has ticked for #{ctx.root}"
  end

  @tag scenario: "coding-loop/FR-2155/S2"
  test "a watch that ticks is named with its cause, a stale one with its last tick", ctx do
    answered!(ctx.root, "a")
    HealthPass.ticked(ctx.root, 60, later(20), %{"ready" => 1, "cause" => "limit_wait"})

    assert [%{cause: cause}] = late(ctx, later(20))
    assert cause =~ "a watch ticks for #{ctx.root}"
    assert cause =~ "limit_wait"

    assert [%{cause: cause}] = late(ctx, later(40))
    assert cause =~ "the watch of #{ctx.root} last ticked at "
  end

  @tag scenario: "coding-loop/FR-2155/S3"
  test "a started delivery resolves the alert", ctx do
    for change <- ["a", "b"], do: answered!(ctx.root, change)
    key = "alert:answer:undelivered:" <> ctx.root
    pass = fn -> HealthPass.run(ctx.root, log: ctx.log, units: nil, now: later(20)) end

    assert key in pass.().opened
    [first, second] = Delivery.recorded(ctx.root)
    Delivery.started(ctx.root, first, "owner")
    refute key in pass.().resolved
    Delivery.started(ctx.root, second, "owner")
    assert key in pass.().resolved
  end
end
