defmodule Lagrange.Promoted.OffboardingCompletesAndStopsBilling.DeidentifyLegacyRowsTest do
  @moduledoc """
  Promoted out of the archived change offboarding-completes-and-stops-billing.

  `metering/FR-029/S1` -- a priced legacy per-token row is de-identified.
  `metering/FR-029/S2` -- a new priced per-token row is still refused.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Metering
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators

  defp attrs(tenant, unit) do
    %{
      tenant_ref: tenant.id,
      source: "legacy-#{System.unique_integer([:positive])}",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :backend_reported,
      unit: unit,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      quantity: Decimal.new(1000),
      amount: Decimal.new("2.50"),
      currency: "USD",
      period_start: ~U[2026-05-01 00:00:00.000000Z],
      period_end: ~U[2026-06-01 00:00:00.000000Z],
      occurred_at: ~U[2026-05-15 00:00:00.000000Z]
    }
  end

  describe "metering/FR-029/S1" do
    @tag subject: "Lagrange.Metering.ConsumptionRecord/finalize-rewrites-per-token-row"
    test "finalize rewrites a per-token row that carries a price, amounts unchanged" do
      admin = Generators.Accounts.platform_admin()
      tenant = Generators.Tenancy.active_tenant()

      row = Metering.record_consumption!(attrs(tenant, :requests), authorize?: false)

      {:ok, _} =
        Ecto.Adapters.SQL.query(
          Lagrange.Platform.TestRepo,
          "UPDATE consumption_records SET unit = 'input_tokens' WHERE id = $1",
          [Ecto.UUID.dump!(row.id)]
        )

      assert Ash.get!(ConsumptionRecord, row.id, authorize?: false).unit == :input_tokens

      {:ok, offboarding} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert :ok = Tenancy.finalize_offboarding(offboarding, actor: admin)

      record = Ash.get!(ConsumptionRecord, row.id, authorize?: false)
      assert record.tenant_deidentified
      refute record.tenant_ref == tenant.id
      assert Decimal.equal?(record.amount, Decimal.new("2.50"))
      assert record.currency == "USD"
    end
  end

  describe "metering/FR-029/S2" do
    @tag subject: "Lagrange.Metering/new-per-token-row-with"
    test "a new per-token row with an amount is refused on create" do
      tenant = Generators.Tenancy.active_tenant()

      assert {:error, error} =
               Metering.record_consumption(attrs(tenant, :input_tokens), authorize?: false)

      assert Exception.message(error) =~ "a per-token unit must not carry an amount"
    end
  end
end
