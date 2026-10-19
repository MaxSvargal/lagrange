# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-manage-tenants-from-the-admin/contract/operator_transitions_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/tenants.exs", __DIR__)

defmodule Axonn.Promoted.ManageTenantsFromTheAdmin.ManageTenants.OperatorTransitionsTest do
  @moduledoc """
  `tenancy/FR-011/S1` -- an operator's suspension carries its reason into the
  tenant's audit events, naming the operator; the same transitions made by
  the platform's system actor need no reason.
  `admin-console/FR-008/S1` -- offboarding with a name that is not the
  tenant's leaves its state unchanged.

  Both are graded on the resource's actions, not on a form: the action is
  where a crafted event with a wrong name would change state.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Tenancy
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.ManageTenantsFromTheAdmin.ManageTenants.Support

  setup {Support, :operator_auth}

  describe "tenancy/FR-011/S1" do
    @tag subject: "Axonn.Tenancy/suspension-operator-and-reason-are"
    @tag given: [:tenant]
    test "the suspension, the operator and the reason are in the tenant's history", %{
      tenant: tenant
    } do
      operator = Support.stepped_up!()
      assert {:ok, suspended} = Tenancy.suspend_tenant(tenant, "chargeback", actor: operator)
      assert suspended.state == :suspended

      assert [event] = Enum.filter(Support.audit_for(tenant.id), &(&1.action == "suspend"))
      assert event.operator_id == operator.id
      assert event.reason == "chargeback"
    end

    @tag subject: "Axonn.Tenancy/operator-resume-needs-reason-and"
    @tag given: [:tenant]
    test "an operator's resume needs a reason, and records it", %{tenant: tenant} do
      operator = Support.stepped_up!()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "chargeback", actor: operator)

      assert {:error, _} = Tenancy.resume_tenant(tenant, actor: operator)
      assert Support.tenant!(tenant).state == :suspended

      assert {:ok, resumed} =
               Tenancy.resume_tenant(tenant, %{reason: "paid in full"}, actor: operator)

      assert resumed.state == :active

      assert [event] = Enum.filter(Support.audit_for(tenant.id), &(&1.action == "resume"))
      assert event.operator_id == operator.id
      assert event.reason == "paid in full"
    end

    @tag subject: "Axonn.Tenancy/system-actor-suspends-resumes-and"
    @tag given: [:tenant]
    test "the system actor suspends, resumes and offboards as before, without a reason", %{
      tenant: tenant
    } do
      admin = Support.system_actor()
      assert {:ok, tenant} = Tenancy.suspend_tenant(tenant, "billing", actor: admin)
      assert {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)
      assert tenant.state == :active
      assert {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert tenant.state == :offboarding
    end
  end

  describe "admin-console/FR-008/S1" do
    setup do
      %{operator: Support.stepped_up!(), tenant: Generators.Tenancy.active_tenant()}
    end

    defp offboard(tenant, operator, input),
      do: Tenancy.offboard_tenant(tenant, input, actor: operator)

    @tag subject: "Axonn.Tenancy/mistyped-name-leaves-state-unchanged"
    test "a mistyped name leaves the state unchanged", %{operator: op, tenant: tenant} do
      assert {:error, _} =
               offboard(tenant, op, %{reason: "closing", confirm_name: tenant.name <> "x"})

      assert Support.tenant!(tenant).state == :active
      refute Enum.any?(Support.audit_for(tenant.id), &(&1.action == "offboard"))
    end

    @tag subject: "Axonn.Tenancy/name-is-compared-exactly-another"
    test "the name is compared exactly: another case is not the name",
         %{operator: op, tenant: tenant} do
      variant = String.upcase(tenant.name)
      assert variant != tenant.name

      assert {:error, _} = offboard(tenant, op, %{reason: "closing", confirm_name: variant})
      assert Support.tenant!(tenant).state == :active
    end

    @tag subject: "Axonn.Tenancy/no-name-or-no-reason"
    test "no name, or no reason, does not offboard", %{operator: op, tenant: tenant} do
      assert {:error, _} = offboard(tenant, op, %{reason: "closing"})
      assert {:error, _} = offboard(tenant, op, %{confirm_name: tenant.name})
      assert Support.tenant!(tenant).state == :active
    end

    @tag subject: "Axonn.Tenancy/name-typed-with-stray-spaces"
    test "the name typed with stray spaces, and a reason, offboards",
         %{operator: op, tenant: tenant} do
      assert {:ok, offboarding} =
               offboard(tenant, op, %{reason: "closing", confirm_name: "  #{tenant.name} "})

      assert offboarding.state == :offboarding

      assert [event] = Enum.filter(Support.audit_for(tenant.id), &(&1.action == "offboard"))
      assert event.reason == "closing"
    end

    @tag subject: "Axonn.Tenancy/offboarding-needs-fresh-second-factor"
    test "offboarding needs a fresh second factor", %{tenant: tenant} do
      operator = Support.operator!()

      assert {:error, _} =
               offboard(tenant, operator, %{reason: "closing", confirm_name: tenant.name})

      assert Support.tenant!(tenant).state == :active
    end
  end
end
