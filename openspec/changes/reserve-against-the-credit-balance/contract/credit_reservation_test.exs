Code.require_file("support.exs", __DIR__)

defmodule Lagrange.Contract.ReserveCredits.CreditReservationTest do
  @moduledoc """
  `billing/FR-032` and `billing/FR-023/S3`: a reservation holds credits from
  the balance atomically, in the order, whole or not at all.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Billing.{CreditPacks, CreditReservations}
  alias Lagrange.Contract.ReserveCredits.Support
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    Support.plan!("free", 0)
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  describe "billing/FR-032/S1 -- two reservations cannot share one balance" do
    @describetag scenario: "billing/FR-032/S1"

    test "exactly one of two concurrent reservations of 80 holds", %{tenant: tenant} do
      grant = Support.grant!(tenant, 100, Support.days(60))

      results =
        ["a", "b"]
        |> Enum.map(fn key ->
          Task.async(fn -> CreditReservations.reserve(tenant.id, key, 80) end)
        end)
        |> Task.await_many(30_000)

      assert [{:ok, _held}] = Enum.filter(results, &match?({:ok, _}, &1))
      assert [{:error, {:insufficient_credits, 60}}] = Enum.reject(results, &match?({:ok, _}, &1))
      assert Support.left(grant) == 20
    end
  end

  describe "billing/FR-032/S2 -- a hold follows the order" do
    @describetag scenario: "billing/FR-032/S2"

    test "included first, then March, then June", %{tenant: tenant} do
      Support.plan!("free", 20)
      march = Support.grant!(tenant, 30, Support.days(30))
      june = Support.grant!(tenant, 50, Support.days(100))

      assert {:ok, held} = CreditReservations.reserve(tenant.id, "k", 60)

      assert held.allowance_held == 20
      assert held.grant_holds == %{march.id => 30, june.id => 10}
      assert Support.left(march) == 0
      assert Support.left(june) == 40
    end
  end

  describe "billing/FR-032/S3 -- a short balance holds nothing" do
    @describetag scenario: "billing/FR-032/S3"

    test "refused, short by 20, with grants and standing unchanged", %{tenant: tenant} do
      grant = Support.grant!(tenant, 30, Support.days(30))
      before = Support.standing!(tenant)

      assert {:error, {:insufficient_credits, 20}} =
               CreditReservations.reserve(tenant.id, "k", 50)

      assert Support.left(grant) == 30
      assert Support.standing!(tenant) == before
      assert before.credits_left == 30
      assert before.held_credits == 0
    end
  end

  describe "billing/FR-032/S4 -- a repeated press reserves once" do
    @describetag scenario: "billing/FR-032/S4"

    test "the same key and amount answers the first, another amount is refused", %{tenant: tenant} do
      grant = Support.grant!(tenant, 100, Support.days(30))

      assert {:ok, first} = CreditReservations.reserve(tenant.id, "k", 40)
      assert {:ok, again} = CreditReservations.reserve(tenant.id, "k", 40)
      assert again.id == first.id
      assert Support.left(grant) == 60

      assert {:error, :key_reused} = CreditReservations.reserve(tenant.id, "k", 50)
      assert Support.left(grant) == 60
      assert CreditPacks.balance(tenant.id) == 60
    end
  end

  describe "billing/FR-023/S3 -- a held credit is not drawn again" do
    @describetag scenario: "billing/FR-023/S3"

    test "metered consumption past the allowance takes nothing from a held grant", %{
      tenant: tenant
    } do
      grant = Support.grant!(tenant, 50, Support.days(30))
      assert {:ok, _held} = CreditReservations.reserve(tenant.id, "k", 50)

      Support.consume!(tenant, 10)

      standing = Support.standing!(tenant)
      assert Support.left(grant) == 0
      assert standing.hard_limit?
      assert standing.grant_credits == 0
      assert standing.held_credits == 50
    end
  end
end
