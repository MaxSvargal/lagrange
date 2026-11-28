defmodule Lagrange.Hosting.HostWakeBoundTest do
  @moduledoc """
  The host status reports the wake p50 and p95 of the last 7 days and
  whether the p95 is under the 25 s webhook bound (`sandbox/FR-349`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.Wakes

  @tag scenario: "sandbox/FR-349/S1"
  test "wakes under the bound report their percentiles and under" do
    now = DateTime.utc_now()
    for seconds <- [2, 4, 6, 8], do: wake(seconds * 1_000, now, hours_ago: 1)
    wake(90_000, now, days_ago: 8)

    summary = Wakes.summary(now)

    assert summary == %{count: 4, p50_ms: 4_000, p95_ms: 8_000, under_bound?: true}
    assert Wakes.line(summary) =~ "p50 4.0 s, p95 8.0 s over 4 in 7 days, under the 25 s bound"
  end

  @tag scenario: "sandbox/FR-349/S1"
  test "a p95 past the bound reports over" do
    now = DateTime.utc_now()
    for seconds <- [2, 4, 6, 30], do: wake(seconds * 1_000, now, hours_ago: 2)
    wake(1_000, now, days_ago: 2)

    summary = Wakes.summary(now)

    assert %{count: 5, p50_ms: 4_000, p95_ms: 30_000, under_bound?: false} = summary
    assert Wakes.line(summary) =~ "over the 25 s bound"
  end

  @tag scenario: "sandbox/FR-349/S1"
  test "no wake in the window says so" do
    assert Wakes.line(Wakes.summary(DateTime.add(DateTime.utc_now(), -30, :day))) ==
             "wakes: none in 7 days"
  end

  defp wake(duration_ms, now, ago) do
    occurred_at =
      case ago do
        [hours_ago: hours] -> DateTime.add(now, -hours, :hour)
        [days_ago: days] -> DateTime.add(now, -days, :day)
      end

    OperationLog.record(
      :start,
      %{
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        sandbox_ref: Ash.UUID.generate(),
        duration_ms: duration_ms,
        occurred_at: occurred_at,
        failure_detail: "wake:visitor"
      },
      :ok,
      & &1
    )
  end
end
