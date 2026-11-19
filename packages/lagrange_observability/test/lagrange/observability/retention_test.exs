defmodule Lagrange.Observability.RetentionTest do
  @moduledoc "Raw batches are kept by the day and expire a day at a time (`observability/FR-017`)."
  use Lagrange.Observability.DataCase, async: false, reason: "drops shared batch partitions"

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.HourRollup
  alias Lagrange.Observability.Partitions
  alias Lagrange.Observability.Rollup
  alias Lagrange.Observability.Test.Otlp

  @day_us 86_400_000_000

  setup do
    source =
      Observability.enroll_source!(
        "retention-#{System.unique_integer([:positive])}",
        :server,
        "ops",
        authorize?: false
      )

    %{source: source}
  end

  defp seq(date), do: Date.diff(date, ~D[1970-01-01]) * @day_us + 1_000

  defp statements(fun) do
    test = self()
    handler = "retention-#{inspect(test)}"

    :telemetry.attach(
      handler,
      Repo.config()[:telemetry_prefix] ++ [:query],
      fn _event, _measurements, %{query: query}, _ -> send(test, {:sql, query}) end,
      nil
    )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    collect([])
  end

  defp collect(acc) do
    receive do
      {:sql, query} -> collect([query | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "observability/FR-017/S1"
  test "an expired day goes at once", %{source: source} do
    now = DateTime.utc_now()
    today = DateTime.to_date(now)
    days = Enum.map(0..8, &Date.add(today, -&1))

    for date <- days do
      Partitions.ensure(date)

      Batch
      |> Ash.Changeset.for_create(
        :receive,
        %{source_id: source.id, seq: seq(date), payload: %{"kind" => "metrics", "records" => []}},
        authorize?: false
      )
      |> Ash.create!()
    end

    run = statements(fn -> Partitions.run(now) end)

    kept =
      Batch
      |> Ash.Query.filter(source_id == ^source.id)
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.seq)
      |> Enum.sort()

    assert kept == days |> Enum.take(7) |> Enum.map(&seq/1) |> Enum.sort()
    refute Enum.any?(Partitions.days(), &(&1 in Enum.drop(days, 7)))
    refute Enum.any?(run, &(&1 =~ ~r/\bDELETE\b/i))
  end

  @tag scenario: "observability/FR-017/S2"
  test "a late batch is rolled up, not kept raw", %{source: source} do
    eight_days_ago = DateTime.add(DateTime.utc_now(), -8, :day)
    nanos = DateTime.to_unix(eight_days_ago, :nanosecond)

    body =
      put_in(
        Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}]),
        [
          "resourceMetrics",
          Access.at(0),
          "scopeMetrics",
          Access.at(0),
          "metrics",
          Access.at(0),
          "gauge",
          "dataPoints",
          Access.at(0),
          "timeUnixNano"
        ],
        Integer.to_string(nanos)
      )

    token = source.__metadata__.token
    seq = DateTime.to_unix(eight_days_ago, :microsecond)
    assert Otlp.post("/metrics", token, body, seq).status == 200

    assert [%{payload: %{"records" => []}}] =
             Batch |> Ash.Query.filter(source_id == ^source.id) |> Ash.read!(authorize?: false)

    minute = DateTime.from_unix!(div(nanos, 1_000_000_000) - rem(div(nanos, 1_000_000_000), 60))
    hour = %{minute | minute: 0}

    assert [%{kind: :gauge, count: 1, value: 0.5}] =
             Rollup
             |> Ash.Query.filter(node == ^source.name and minute == ^minute)
             |> Ash.read!(authorize?: false)

    assert [%{count: 1, value: 0.5}] =
             HourRollup
             |> Ash.Query.filter(node == ^source.name and hour == ^hour)
             |> Ash.read!(authorize?: false)

    marked? = fn ->
      Batch |> Ash.Query.filter(source_id == ^source.id) |> Ash.exists?(authorize?: false)
    end

    Partitions.run(DateTime.add(DateTime.utc_now(), 6, :day))
    assert marked?.()
    assert Otlp.post("/metrics", token, body, seq).status == 200

    assert [%{count: 1}] =
             Rollup
             |> Ash.Query.filter(node == ^source.name and minute == ^minute)
             |> Ash.read!(authorize?: false)

    Partitions.run(DateTime.add(DateTime.utc_now(), 8, :day))
    refute marked?.()
  end
end
