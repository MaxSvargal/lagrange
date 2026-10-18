defmodule Axonn.Metering.IsolationTest do
  @moduledoc """
  Metering rows are isolated by **policy alone** (`FR-029`).

  ## Why this test carries more weight than an ordinary policy test

  ⚠️ There is no schema line behind the policy: metering rows share one
  public table with every other tenant's (`tenancy/FR-001`).

  If this policy is wrong, one tenant reads another's consumption, and nothing
  else stops it.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Metering
  alias Axonn.Platform.TestSupport.Generators

  defp attrs(overrides) do
    Map.merge(
      %{
        source: "iso-#{System.unique_integer([:positive])}",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :backend_reported,
        unit: :input_tokens,
        backend_kind: :delegated_cli,
        funding_source: :platform_supplied,
        measurement: :self_reported,
        quantity: Decimal.new(10)
      },
      overrides
    )
  end

  setup do
    admin = Generators.Accounts.platform_admin()
    tenant_a = "tenant-a-#{System.unique_integer([:positive])}"
    tenant_b = "tenant-b-#{System.unique_integer([:positive])}"

    {:ok, _} = Metering.record_consumption(attrs(%{tenant_ref: tenant_a}), actor: admin)
    {:ok, _} = Metering.record_consumption(attrs(%{tenant_ref: tenant_b}), actor: admin)

    %{admin: admin, tenant_a: tenant_a, tenant_b: tenant_b}
  end

  describe "reads are scoped to the owning tenant" do
    @tag subject: "Axonn.Metering/tenant-scope-sees-consumption"
    test "a tenant scope sees only its own consumption", %{tenant_a: a, tenant_b: b} do
      records =
        Metering.list_consumption!(
          actor: Generators.Accounts.normal_actor(),
          context: %{tenant_id: a}
        )

      refs = records |> Enum.map(& &1.tenant_ref) |> Enum.uniq()

      assert refs == [a],
             "a tenant scope read rows it does not own -- these rows share a schema " <>
               "with every other tenant, so this policy is the ONLY thing separating them"

      refute b in refs
    end

    @tag subject: "Axonn.Metering/admin-path-crosses-tenants-deliberately"
    test "the admin path crosses tenants deliberately", %{admin: admin, tenant_a: a, tenant_b: b} do
      # The explicitly authorized admin path FR-029 needs for billing work.
      # Asserted so the scoped read above cannot pass merely because nothing
      # is readable at all.
      refs = Metering.list_consumption!(actor: admin) |> Enum.map(& &1.tenant_ref)

      assert a in refs
      assert b in refs
    end
  end

  describe "writes are the platform's alone" do
    @tag subject: "Axonn.Metering/tenant-actor-record-consumption"
    test "a tenant actor cannot record consumption", %{tenant_a: a} do
      # A tenant that could write here could write its own invoice.
      assert {:error, _} =
               Metering.record_consumption(
                 attrs(%{tenant_ref: a}),
                 actor: Generators.Accounts.normal_actor(),
                 context: %{tenant_id: a}
               )
    end
  end

  describe "accounting gaps carry the same isolation" do
    @tag subject: "Axonn.Metering/tenant-scope-reads-gaps"
    test "a tenant scope reads only its own gaps", %{admin: admin, tenant_a: a, tenant_b: b} do
      {:ok, _} =
        Metering.record_accounting_gap(
          %{tenant_ref: a, reason: :write_failed},
          actor: admin
        )

      {:ok, _} =
        Metering.record_accounting_gap(
          %{tenant_ref: b, reason: :backend_silent},
          actor: admin
        )

      refs =
        Metering.list_accounting_gaps!(
          actor: Generators.Accounts.normal_actor(),
          context: %{tenant_id: a}
        )
        |> Enum.map(& &1.tenant_ref)
        |> Enum.uniq()

      assert refs == [a]
    end
  end
end
