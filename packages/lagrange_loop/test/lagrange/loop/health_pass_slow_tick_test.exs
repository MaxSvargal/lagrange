defmodule Lagrange.Loop.HealthPassSlowTickTest do
  # protects: coding-loop/FR-2156 a watch whose last ticks all ran over their budget is
  # one alert that names their lengths and the hottest frame.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.HealthPass

  @t0 ~U[2026-11-28 09:00:00Z]
  @withdraw "Lagrange.Loop.Inbox.withdraw/3"

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), log: Path.join(dir, "decisions.tsv")}
  end

  defp tick(ctx, ms, hot),
    do: HealthPass.ticked(ctx.root, 60, @t0, %{}, {ms, hot})

  defp watch(ctx, minutes \\ 0) do
    now = DateTime.add(@t0, minutes * 60)
    findings = HealthPass.findings(log: ctx.log, units: nil, now: now)
    for %{key: "watch:" <> _} = f <- findings, do: f
  end

  @tag scenario: "coding-loop/FR-2156/S1"
  test "three slow ticks are one finding with their lengths and the hottest frame", ctx do
    tick(ctx, 58_000, [{"Lagrange.Loop.Git.run/2", 20}])
    tick(ctx, 61_000, [{"Lagrange.Loop.Git.run/2", 11}, {@withdraw, 73}])
    assert watch(ctx) == []

    tick(ctx, 62_000, [{@withdraw, 70}])
    assert [slow] = watch(ctx)
    assert slow.key == "watch:slow:" <> ctx.root
    assert slow.cause =~ "58000 ms, 61000 ms, 62000 ms"
    assert slow.cause =~ "#{@withdraw}=73%"

    tick(ctx, 4_000, [])
    assert watch(ctx) == []
  end

  @tag scenario: "coding-loop/FR-2156/S2"
  test "one slow tick is no finding", ctx do
    for ms <- [4_000, 5_000, 62_000], do: tick(ctx, ms, [])
    assert watch(ctx) == []
    for ms <- [4_000, 5_000], do: tick(ctx, ms, [])
    assert watch(ctx) == []
  end

  @tag scenario: "coding-loop/FR-2156/S3"
  test "a stale watch names its last tick", ctx do
    tick(ctx, 2_087_889, [{@withdraw, 93}])
    assert [stale] = watch(ctx, 40)
    assert stale.key == "watch:" <> ctx.root
    assert stale.cause =~ "2087889 ms"
    assert stale.cause =~ "#{@withdraw}=93%"
  end
end
