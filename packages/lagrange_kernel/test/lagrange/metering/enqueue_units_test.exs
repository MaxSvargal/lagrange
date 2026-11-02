defmodule Lagrange.Metering.EnqueueUnitsTest do
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog

  require Ash.Query

  alias Lagrange.Metering
  alias Lagrange.Metering.AccountingGap
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.Metering.Workers.MeteringWriter

  @units [:requests, :input_tokens, :output_tokens, :cached_input_tokens, :cache_creation_tokens]

  defp units(overrides \\ %{}) do
    call = System.unique_integer([:positive])

    for unit <- @units do
      Map.merge(
        %{
          source: "enqueue-units-test",
          source_event_id: "#{call}:#{unit}",
          key_origin: :backend_reported,
          tenant_ref: "tenant-#{call}",
          unit: unit,
          backend_kind: :api,
          funding_source: :platform_supplied,
          measurement: :platform_observed,
          quantity: Decimal.new(10)
        },
        overrides
      )
    end
  end

  defp oban_inserts(fun) do
    test = self()
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    id = "enqueue-units-#{inspect(test)}"

    :telemetry.attach(
      id,
      [:lagrange, :platform, :test_repo, :query],
      fn
        _event, _measure, %{query: "INSERT INTO \"public\".\"oban_jobs\"" <> _}, _config ->
          if self() == test, do: Agent.update(counter, &(&1 + 1))

        _event, _measure, _meta, _config ->
          :ok
      end,
      nil
    )

    try do
      fun.()
      Agent.get(counter, & &1)
    after
      :telemetry.detach(id)
    end
  end

  defp recorded(units) do
    ids = Enum.map(units, & &1.source_event_id)

    ConsumptionRecord
    |> Ash.Query.filter(source_event_id in ^ids)
    |> Ash.read!(authorize?: false)
  end

  defp gaps(units) do
    ids = Enum.map(units, & &1.source_event_id)

    AccountingGap
    |> Ash.Query.filter(source_event_id in ^ids)
    |> Ash.read!(authorize?: false)
  end

  defp drain, do: Oban.drain_queue(queue: :metering_write)

  @tag scenario: "metering/FR-039/S1"
  test "one insert enqueues a call's five units, and a replay writes each once" do
    units = units()

    assert oban_inserts(fn -> assert Metering.enqueue_units(units) == :ok end) == 1
    assert length(all_enqueued(worker: MeteringWriter)) == 5

    assert %{success: 5} = drain()
    assert Metering.enqueue_units(units) == :ok
    assert %{success: 5} = drain()

    assert recorded(units) |> Enum.map(& &1.unit) |> Enum.sort() == Enum.sort(@units)
  end

  @tag scenario: "metering/FR-039/S2"
  test "a refused insert records each of the five units as a gap and leaves the call's result" do
    units = units(%{run_ref: self()})

    capture_log(fn -> assert Metering.enqueue_units(units) == :ok end)

    assert all_enqueued(worker: MeteringWriter) == []
    assert recorded(units) == []

    assert gaps(units) |> Enum.map(& &1.source_event_id) |> Enum.sort() ==
             units |> Enum.map(& &1.source_event_id) |> Enum.sort()
  end
end
