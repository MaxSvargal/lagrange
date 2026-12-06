Code.require_file("support.exs", __DIR__)

defmodule Lagrange.Contract.ReserveCredits.CoveredConsumptionTest do
  @moduledoc "`metering/FR-040`: covered consumption is not counted twice."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Billing.CreditReservations
  alias Lagrange.Contract.ReserveCredits.Support
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    Support.plan!("free", 100)
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  describe "metering/FR-040/S1 -- a covered call counts once" do
    @describetag scenario: "metering/FR-040/S1"

    test "used rises by what settled, and the record keeps its cost", %{tenant: tenant} do
      {:ok, held} = CreditReservations.reserve(tenant.id, "k", 50)
      assert held.allowance_held == 50

      Support.consume!(tenant, 38, credit_reservation_id: held.id, run_ref: "run-1")

      Support.consume!(tenant, 0,
        credit_reservation_id: held.id,
        run_ref: "run-1",
        unit: :requests,
        quantity: Decimal.new(1),
        amount: Decimal.new("1.25"),
        currency: "USD"
      )

      assert Support.standing!(tenant).used_credits == 0

      {:ok, _} = CreditReservations.settle(tenant.id, "k", "a", 40)
      {:ok, _} = CreditReservations.close(tenant.id, "k")

      standing = Support.standing!(tenant)
      assert standing.used_credits == 40
      assert standing.held_credits == 0
      assert [%{cost: cost}] = Lagrange.Metering.run_totals_by_model("run-1")
      assert Decimal.equal?(cost, Decimal.new("1.25"))
    end
  end

  describe "metering/FR-040/S2 -- standing shows what is held" do
    @describetag scenario: "metering/FR-040/S2"

    test "30 held and 30 fewer credits left", %{tenant: tenant} do
      before = Support.standing!(tenant)
      assert {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 30)

      standing = Support.standing!(tenant)
      assert standing.held_credits == 30
      assert standing.credits_left == before.credits_left - 30
      assert standing.used_credits == before.used_credits
    end
  end
end
