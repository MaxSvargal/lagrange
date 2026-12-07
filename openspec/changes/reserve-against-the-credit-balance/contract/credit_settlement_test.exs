Code.require_file("support.exs", __DIR__)

defmodule Lagrange.Contract.ReserveCredits.CreditSettlementTest do
  @moduledoc """
  `billing/FR-033`: a reservation settles by part, closes returning the rest
  to the latest-expiring sources, and is released when abandoned.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Billing.{CreditPacks, CreditReservations}
  alias Lagrange.Contract.ReserveCredits.Support
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    Support.plan!("free", 0)
    tenant = Generators.Tenancy.active_tenant()
    %{tenant: tenant}
  end

  describe "billing/FR-033/S1 -- a part settles once" do
    @describetag scenario: "billing/FR-033/S1"

    test "part a at 20 twice settles 20", %{tenant: tenant} do
      Support.grant!(tenant, 50, Support.days(30))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 50)

      assert {:ok, _} = CreditReservations.settle(tenant.id, "k", "a", 20)
      assert {:ok, again} = CreditReservations.settle(tenant.id, "k", "a", 20)

      assert again.settled_credits == 20
      assert again.parts == %{"a" => 20}
    end
  end

  describe "billing/FR-033/S2 -- closing returns the rest" do
    @describetag scenario: "billing/FR-033/S2"

    test "June gets 20 back and March nothing", %{tenant: tenant} do
      march = Support.grant!(tenant, 30, Support.days(30))
      june = Support.grant!(tenant, 30, Support.days(100))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 60)

      {:ok, _} = CreditReservations.settle(tenant.id, "k", "a", 25)
      {:ok, _} = CreditReservations.settle(tenant.id, "k", "b", 15)
      assert {:ok, closed} = CreditReservations.close(tenant.id, "k")

      assert closed.settled_credits == 40
      assert closed.closed_at
      assert Support.left(march) == 0
      assert Support.left(june) == 20
    end

    test "closing twice returns once", %{tenant: tenant} do
      june = Support.grant!(tenant, 30, Support.days(100))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 30)

      assert {:ok, _} = CreditReservations.close(tenant.id, "k")
      assert {:ok, _} = CreditReservations.close(tenant.id, "k")
      assert Support.left(june) == 30
    end
  end

  describe "billing/FR-033/S3 -- a grant that expired during the hold" do
    @describetag scenario: "billing/FR-033/S3"

    test "the return is a new grant naming its source", %{tenant: tenant} do
      grant = Support.grant!(tenant, 30, Support.days(10))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 30)
      Ash.Seed.update!(grant, %{expires_at: Support.days(-1)})

      now = DateTime.utc_now()
      assert {:ok, _} = CreditReservations.close(tenant.id, "k", now: now)

      assert Support.left(grant) == 0

      assert [returned] =
               Enum.filter(CreditPacks.grants(tenant.id), &(&1.returned_from_id == grant.id))

      assert returned.credits == 30
      assert returned.credits_left == 30
      assert DateTime.diff(returned.expires_at, now, :day) in 29..30
      assert CreditPacks.balance(tenant.id) == 30
    end
  end

  describe "billing/FR-025 -- a refund follows a returned grant" do
    @describetag subject:
                   "Lagrange.Billing.Changes.TakeBackReturned/refund-covers-returned-credits"

    test "refunding the source takes back the credits returned from it", %{tenant: tenant} do
      grant = Support.grant!(tenant, 30, Support.days(10))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 30)
      Ash.Seed.update!(grant, %{expires_at: Support.days(-1)})
      {:ok, _} = CreditReservations.close(tenant.id, "k")
      assert CreditPacks.balance(tenant.id) == 30

      Lagrange.Billing.refund_credit_grant!(grant, "customer asked",
        actor: Generators.Accounts.platform_admin()
      )

      assert CreditPacks.balance(tenant.id) == 0
    end
  end

  describe "billing/FR-033/S4 -- a part larger than the hold is capped" do
    @describetag scenario: "billing/FR-033/S4"

    test "settled credits are 10 and the excess of 4 is reported", %{tenant: tenant} do
      grant = Support.grant!(tenant, 10, Support.days(30))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 10)

      log =
        capture_log(fn ->
          send(self(), {:settled, CreditReservations.settle(tenant.id, "k", "a", 14)})
        end)

      assert_received {:settled, {:ok, held}}
      assert held.settled_credits == 10
      assert Support.left(grant) == 0
      assert log =~ "credit reservation excess"
      assert log =~ "excess: 4"
    end
  end

  describe "billing/FR-033/S5 -- an abandoned reservation is released" do
    @describetag scenario: "billing/FR-033/S5"

    test "the sweep returns it and a late part charges nothing", %{tenant: tenant} do
      grant = Support.grant!(tenant, 10, Support.days(30))
      past = DateTime.add(DateTime.utc_now(), -120, :second)
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 10, now: past, hold_for: 60)
      assert Support.left(grant) == 0

      released = capture_log(fn -> assert CreditReservations.release_abandoned() == 1 end)
      assert released =~ "credit reservation released"
      assert Support.left(grant) == 10

      late_log =
        capture_log(fn ->
          send(self(), {:late, CreditReservations.settle(tenant.id, "k", "a", 10)})
        end)

      assert_received {:late, {:ok, late}}
      assert late.settled_credits == 0
      assert late_log =~ "credit reservation late_part"
      assert Support.left(grant) == 10
    end

    test "a reservation still within its hold is left alone", %{tenant: tenant} do
      grant = Support.grant!(tenant, 10, Support.days(30))
      {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 10)

      assert CreditReservations.release_abandoned() == 0
      assert Support.left(grant) == 0
    end
  end
end
