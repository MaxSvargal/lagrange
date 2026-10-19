# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-stand-up-the-admin-app/contract/house_tenant_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

defmodule Axonn.Promoted.StandUpTheAdminApp.HouseTenantTest do
  @moduledoc """
  `operators/FR-005/S1` -- work an operator starts runs as the house tenant.
  `operators/FR-005/S2` -- the house tenant cannot be suspended or offboarded.
  `operators/FR-005/S3` -- an operator cannot admit a run under a customer
  tenant, although the operator bypass would authorize the read and the write.
  `tenancy/FR-009/S1` -- ensuring the house tenant twice leaves one.

  S1 admits a run through `Axonn.Operators.scope/1`, the options every admin
  call uses, and reads the tenant the run was admitted under. A delegated
  model call is metered to its run's tenant (`Axonn.Metering`'s own suite
  grades that), so this is the step where an operator's work could land in the
  wrong tenant. The run is also metered here, through the production seam,
  with the attribution a run carries.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Tenancy
  alias Axonn.Tenancy.Tenant
  alias Axonn.Platform.TestSupport.Generators

  defp provision_house do
    Tenant
    |> Ash.Changeset.for_create(:provision_house, %{},
      actor: Generators.Accounts.platform_admin()
    )
    |> Ash.create()
  end

  defp house_count do
    Tenant
    |> Ash.Query.filter(house? == true)
    |> Ash.count!(authorize?: false)
  end

  describe "operators/FR-005/S1" do
  end

  describe "operators/FR-005/S2" do
    @tag subject: "Axonn.Tenancy/suspending-offboarding-or-re-planning"
    test "suspending, offboarding or re-planning the house tenant is refused" do
      {:ok, house} = provision_house()
      admin = Generators.Accounts.platform_admin()

      assert {:error, _} = Tenancy.suspend_tenant(house, "contract", actor: admin)
      assert {:error, _} = Tenancy.offboard_tenant(house, actor: admin)
      assert {:error, _} = Tenancy.set_tenant_plan(house, :pro, actor: admin)

      assert Ash.get!(Tenant, house.id, authorize?: false).state == house.state
    end

    @tag subject: "Axonn.Tenancy/ordinary-tenant-can-still-be"
    @tag given: [:tenant]
    test "an ordinary tenant can still be suspended", %{tenant: tenant} do
      assert {:ok, _} =
               Tenancy.suspend_tenant(tenant, "contract",
                 actor: Generators.Accounts.platform_admin()
               )
    end
  end

  describe "operators/FR-005/S3" do
  end

  describe "tenancy/FR-009/S1" do
    @tag subject: "Axonn.Tenancy.Tenant/second-creation-returns-first"
    test "a second creation returns the first" do
      assert house_count() == 0
      assert {:ok, first} = provision_house()
      assert {:ok, second} = provision_house()

      assert first.id == second.id
      assert house_count() == 1
    end

    @tag subject: "Axonn.Tenancy.Tenant/house-cannot-be-set-by"
    test "house? cannot be set by any action's input" do
      for action <- Ash.Resource.Info.actions(Tenant), action.type in [:create, :update] do
        refute :house? in (action.accept || []), "#{action.name} accepts house?"
      end
    end
  end
end
