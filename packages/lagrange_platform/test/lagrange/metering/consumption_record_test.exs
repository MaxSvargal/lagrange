defmodule Lagrange.Metering.ConsumptionRecordTest do
  @moduledoc """
  The authoritative consumption record behaves as `FR-025` and `FR-028`
  specify (015 T010–T017).

  Two claims carry the guarantee and are therefore asserted against a real
  database rather than reasoned about:

  1. **Idempotence is arbitrated by the unique index**, so a re-reported unit
     collapses onto the same row and does not double-bill.
  2. **Unmeterable is distinguishable from measured zero.** A nullable quantity
     plus a convention would be a comment; the validation pair is a constraint.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- a re-reported unit collapses to one row, and unmeterable is not zero

  alias Lagrange.Metering
  alias Lagrange.Platform.TestSupport.Generators

  defp admin, do: Generators.Accounts.platform_admin()

  defp attrs(overrides) do
    Map.merge(
      %{
        source: "test-#{System.unique_integer([:positive])}",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :backend_reported,
        tenant_ref: "tenant-#{System.unique_integer([:positive])}",
        unit: :input_tokens,
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported,
        quantity: Decimal.new(100)
      },
      overrides
    )
  end

  describe "idempotence (FR-025)" do
    @tag subject: "Lagrange.Metering/same-source-source-event-id"
    test "the same (source, source_event_id) collapses onto one row" do
      a = attrs(%{source: "billing", source_event_id: "unit-1"})

      {:ok, first} = Metering.record_consumption(a, actor: admin())

      # Re-reported with a DIFFERENT quantity. Content must be preserved, not
      # overwritten -- a backend that re-reports a corrected figure must not be
      # able to rewrite history through the idempotency path.
      {:ok, second} =
        Metering.record_consumption(%{a | quantity: Decimal.new(999)}, actor: admin())

      assert second.id == first.id,
             "a re-reported unit created a second row -- the account is double-counted"

      assert Decimal.equal?(second.quantity, Decimal.new(100)),
             "the duplicate overwrote the original quantity; upsert_fields [] must preserve content"
    end

    @tag subject: "Lagrange.Metering/caller-tell-duplicate-first-write"
    test "a caller can tell a duplicate from a first write" do
      # ⚠️ The key is `:upsert_action`, NOT `:upsert_skipped`. On PG 17
      # AshPostgres upserts via MERGE, which reports per row whether it
      # inserted or updated (data_layer.ex:2315-2319); `:upsert_skipped` is set
      # only on the ON CONFLICT fallback, which PG 17 never takes.
      #
      # This test is the reason that matters: a duplicate check written against
      # `:upsert_skipped` reads nil on every write and never fires.
      a = attrs(%{source: "billing", source_event_id: "unit-2"})

      {:ok, first} = Metering.record_consumption(a, actor: admin())
      {:ok, second} = Metering.record_consumption(a, actor: admin())

      assert first.__metadata__.upsert_action == :insert
      assert second.__metadata__.upsert_action == :update

      refute Map.has_key?(second.__metadata__, :upsert_skipped),
             "`:upsert_skipped` is now present -- the MERGE path may have changed; " <>
               "re-check which key callers should read before relying on either"
    end

    @tag subject: "Lagrange.Metering/different-source-event-id-distinct"
    test "a different source_event_id is a distinct unit" do
      # The other direction, so idempotence cannot be satisfied by collapsing
      # everything onto one row.
      {:ok, a} = Metering.record_consumption(attrs(%{source_event_id: "d-1"}), actor: admin())
      {:ok, b} = Metering.record_consumption(attrs(%{source_event_id: "d-2"}), actor: admin())

      refute a.id == b.id
    end
  end

  describe "unmeterable is not zero (FR-028)" do
    @tag subject: "Lagrange.Metering/unmeterable-unit-must-carry-quantity"
    test "an unmeterable unit must not carry a quantity" do
      assert {:error, _} =
               Metering.record_consumption(
                 attrs(%{measurement: :unmeterable}),
                 actor: admin()
               )
    end

    @tag subject: "Lagrange.Metering/unmeterable-unit-without-quantity-accepted"
    test "an unmeterable unit without a quantity is accepted" do
      assert {:ok, record} =
               Metering.record_consumption(
                 attrs(%{measurement: :unmeterable}) |> Map.drop([:quantity]),
                 actor: admin()
               )

      assert is_nil(record.quantity)
    end

    @tag subject: "Lagrange.Metering/measured-unit-must-carry-quantity"
    test "a measured unit must carry a quantity" do
      assert {:error, _} =
               Metering.record_consumption(
                 attrs(%{}) |> Map.drop([:quantity]),
                 actor: admin()
               )
    end

    @tag subject: "Lagrange.Metering/measured-zero-accepted-stays-distinguishable"
    test "a measured ZERO is accepted and stays distinguishable" do
      # The whole point of FR-028. If this were rejected, callers would report
      # zero consumption as unmeterable and the two would merge.
      assert {:ok, record} =
               Metering.record_consumption(
                 attrs(%{quantity: Decimal.new(0)}),
                 actor: admin()
               )

      assert Decimal.equal?(record.quantity, Decimal.new(0))
      assert record.measurement == :self_reported
    end

    # No code path writes `:platform_observed`, but it stays in the closed set:
    # retained rows carry it and `:record` is an upsert. A `MeteringWriter` job
    # retried with it must still be writable, or the unit is lost,
    # and an invoice must stay reconstructable from history.
    @tag subject: "Lagrange.Metering/platform-observed-still-accepted-rows"
    test "🔒 :platform_observed is still accepted, for rows written before D106" do
      assert {:ok, record} =
               Metering.record_consumption(
                 attrs(%{measurement: :platform_observed}),
                 actor: admin()
               )

      assert record.measurement == :platform_observed
    end

    # Same argument, the other retained member. See `ConsumptionRecord`.
    @tag subject: "Lagrange.Metering/backend-kind-direct-api-still"
    test "🔒 backend_kind :direct_api is still accepted, for rows written before D106" do
      assert {:ok, record} =
               Metering.record_consumption(
                 attrs(%{backend_kind: :direct_api}),
                 actor: admin()
               )

      assert record.backend_kind == :direct_api
    end
  end

  describe "closed sets and defaults" do
    @tag subject: "Lagrange.Metering/unit-outside-closed-set-rejected"
    test "a unit outside the closed set is rejected" do
      assert {:error, _} = Metering.record_consumption(attrs(%{unit: :bananas}), actor: admin())
    end

    @tag subject: "Lagrange.Metering/occurred-defaults-caller-supply-one"
    test "occurred_at defaults when the caller does not supply one" do
      {:ok, record} = Metering.record_consumption(attrs(%{}), actor: admin())
      refute is_nil(record.occurred_at)
    end

    @tag subject: "Lagrange.Metering/caller-supplied-occurred-wins-over"
    test "a caller-supplied occurred_at wins over the default" do
      # The caller knows when consumption happened; this changeset only knows
      # when it was written down.
      then = ~U[2026-01-01 00:00:00.000000Z]
      {:ok, record} = Metering.record_consumption(attrs(%{occurred_at: then}), actor: admin())
      assert DateTime.compare(record.occurred_at, then) == :eq
    end
  end
end
