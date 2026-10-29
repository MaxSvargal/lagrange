defmodule Lagrange.Metering.IdempotenceTest do
  @moduledoc """
  Replaying consumption reports in any order, with arbitrary duplicates, yields
  the same total as reporting each unit once (015 T024, quickstart Scenario 3,
  `SC-014`, `SC-002`, `FR-025`).

  ## Why this asserts on totals, not row counts

  `upsert_fields []` is **not** `DO NOTHING`. It degenerates to the identity
  keys and issues a self-assignment `UPDATE`, so a duplicate report touches the
  row -- writing a dead tuple -- without changing its content. A test counting
  rows would therefore be measuring the wrong thing, and one counting writes
  would fail for a system that is behaving correctly.

  What must hold is that the **billable total** is invariant under replay. That
  is the property a customer would notice being violated.

  ## Why a property rather than examples

  At-least-once delivery means the platform does not control how many times a
  unit arrives, or in what order. Chosen examples test the orderings the author
  thought of; `stream_data` generates the ones they did not.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  alias Lagrange.Platform.TestSupport.Generators

  @units [:input_tokens, :output_tokens, :cached_input_tokens, :cache_creation_tokens]

  @tag subject: "Lagrange.Metering/replay-order-duplication-bills-same"
  property "any replay order with any duplication bills the same total" do
    check all(
            reports <- list_of(report(), min_length: 1, max_length: 8),
            duplication <- list_of(integer(1..3), length: length(reports)),
            shuffle_seed <- integer(),
            max_runs: 25
          ) do
      tenant_ref = "tenant-#{System.unique_integer([:positive])}"
      actor = Generators.Accounts.platform_admin()

      # The reference: each unit reported exactly once, in the order generated.
      reports = dedupe_by_event_id(reports)

      expected =
        reports
        |> Enum.map(& &1.quantity)
        |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

      # The replay: each report repeated 1-3 times, then shuffled wholesale.
      replayed =
        reports
        |> Enum.zip(duplication)
        |> Enum.flat_map(fn {report, times} -> List.duplicate(report, times) end)
        |> deterministic_shuffle(shuffle_seed)

      for report <- replayed do
        assert {:ok, _} =
                 Lagrange.Metering.record_consumption(
                   Map.put(report, :tenant_ref, tenant_ref),
                   actor: actor
                 )
      end

      actual = billed_total(tenant_ref, actor)

      assert Decimal.equal?(actual, expected),
             "replaying #{length(replayed)} reports for #{length(reports)} distinct units " <>
               "billed #{actual} instead of #{expected} -- a duplicate was counted as " <>
               "new consumption (FR-025)"
    end
  end

  @tag subject: "Lagrange.Metering/duplicate-never-overwrites-content-first"
  property "a duplicate never overwrites the content of the first report" do
    check all(report <- report(), max_runs: 20) do
      tenant_ref = "tenant-#{System.unique_integer([:positive])}"
      actor = Generators.Accounts.platform_admin()
      attrs = Map.put(report, :tenant_ref, tenant_ref)

      {:ok, first} = Lagrange.Metering.record_consumption(attrs, actor: actor)

      # The same identity carrying DIFFERENT content. `upsert_fields []` must
      # keep the original: a producer replaying with a corrupted payload must
      # not be able to rewrite what was already banked.
      {:ok, second} =
        Lagrange.Metering.record_consumption(
          %{attrs | quantity: Decimal.add(attrs.quantity, 999)},
          actor: actor
        )

      assert second.id == first.id
      assert Decimal.equal?(second.quantity, first.quantity)
    end
  end

  # metering/FR-026: naming the stage changes nothing about identity. The
  # same unit reported twice is one record, whether or not it names a stage.
  for {label, stage_ref} <- [{"with a stage", "stage-1"}, {"with no stage", nil}] do
    @tag subject: "Lagrange.Metering/same-unit-reported-twice-one/#{label} (metering/FR-026)"
    test "the same unit reported twice is one record, #{label} (metering/FR-026)" do
      tenant_ref = "tenant-#{System.unique_integer([:positive])}"
      actor = Generators.Accounts.platform_admin()

      attrs = %{
        source: "delegated_cli",
        source_event_id: "stage-dedup-#{System.unique_integer([:positive])}",
        key_origin: :backend_reported,
        unit: :input_tokens,
        quantity: Decimal.new(42),
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported,
        tenant_ref: tenant_ref,
        stage_ref: unquote(stage_ref),
        call: "execute"
      }

      assert {:ok, _} = Lagrange.Metering.record_consumption(attrs, actor: actor)
      assert {:ok, _} = Lagrange.Metering.record_consumption(attrs, actor: actor)

      assert Decimal.equal?(billed_total(tenant_ref, actor), Decimal.new(42)),
             "a unit reported twice was billed twice"
    end
  end

  defp report do
    gen all(
          event_id <- string(:alphanumeric, min_length: 6, max_length: 12),
          unit <- member_of(@units),
          quantity <- integer(0..10_000)
        ) do
      %{
        source: "delegated_cli",
        source_event_id: "prop-#{event_id}",
        key_origin: :backend_reported,
        unit: unit,
        quantity: Decimal.new(quantity),
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported
      }
    end
  end

  # Two generated reports sharing an event id are the SAME unit by definition,
  # so the reference total must not count both. Without this the property would
  # fail on a collision and look like an idempotence defect.
  defp dedupe_by_event_id(reports) do
    reports
    |> Enum.reverse()
    |> Enum.uniq_by(& &1.source_event_id)
    |> Enum.reverse()
  end

  defp deterministic_shuffle(list, seed) do
    Enum.sort_by(list, fn item -> :erlang.phash2({item.source_event_id, seed}) end)
  end

  defp billed_total(tenant_ref, actor) do
    [query: [filter: [tenant_ref: tenant_ref]], actor: actor]
    |> Lagrange.Metering.list_consumption!()
    |> Enum.map(& &1.quantity)
    |> Enum.reduce(Decimal.new(0), &Decimal.add/2)
  end
end
