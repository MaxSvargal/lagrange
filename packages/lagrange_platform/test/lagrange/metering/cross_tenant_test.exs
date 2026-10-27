defmodule Lagrange.Metering.CrossTenantTest do
  @moduledoc """
  Scenario 15 — tenant A cannot reach tenant B's metering state, across
  **every** public-schema resource in this domain. The rows share one public
  table, so the policy is the whole of the isolation (`FR-029`).

  Organised **by attack, across resources**: the question is "is there a
  resource where the policy does not hold", so a metering resource added
  without policies shows up as a missing row in a table.

    * **Fetch by primary key.** An id crosses tenant boundaries through log
      lines and error bodies. Expected: `Ash.Error.Invalid` wrapping
      `Ash.Error.Query.NotFound`, never `Forbidden`, which confirms the row.
    * **Omit the tenant context.** Must fail closed with `{:ok, []}`.
      mutant: `authorize_if is_nil(^context(:tenant_id))` -> red here only.
    * **Write to one's own tenant.** A tenant that could record its own
      `AccountingGap` could manufacture evidence its consumption was
      unmeasurable.

  ## Why every test establishes the other tenant's row first

  A read returning `[]` is what a correct policy produces, AND what a query
  against an empty table produces. Every assertion below has the row it must
  not see actually present, and pairs the refutation with a positive control
  so a policy forbidding everyone cannot pass either.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [tenant_opts: 2]

  alias Lagrange.Metering
  alias Lagrange.Metering.{AccountingGap, ConsumptionRecord}
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    admin = Generators.Accounts.platform_admin()
    tenant_a = "xt-a-#{System.unique_integer([:positive])}"
    tenant_b = "xt-b-#{System.unique_integer([:positive])}"

    rows_a = seed(tenant_a, admin)
    rows_b = seed(tenant_b, admin)

    %{admin: admin, tenant_a: tenant_a, tenant_b: tenant_b, a: rows_a, b: rows_b}
  end

  describe "🔒 attack: list another tenant's rows (metering/FR-001)" do
    @tag subject: "Lagrange.Metering/resource-leaks-row-across-boundary"
    test "no resource leaks a row across the boundary", ctx do
      # Table-shaped on purpose: a resource added to this domain without
      # policies is a missing entry here rather than an absent test file.
      for {label, list_fun} <- [
            {"consumption", &Metering.list_consumption!/1},
            {"accounting gaps", &Metering.list_accounting_gaps!/1}
          ] do
        refs =
          ctx.tenant_a
          |> tenant_opts(:normal_actor)
          |> list_fun.()
          |> Enum.map(& &1.tenant_ref)
          |> Enum.uniq()

        assert ctx.tenant_a in refs,
               "#{label}: a tenant cannot read its own rows -- the refutation below " <>
                 "would then pass for the wrong reason"

        refute ctx.tenant_b in refs,
               "#{label}: tenant A read tenant B's rows. These live in the public " <>
                 "schema, so this policy is the WHOLE of the isolation."
      end
    end
  end

  describe "🔒 attack: fetch another tenant's row by id (metering/FR-001)" do
    @tag subject: "Lagrange.Metering/resource-returns-row-non-owner"
    test "no resource returns a row to a non-owner asked for by primary key", ctx do
      for {label, resource, mine, theirs} <- [
            {"consumption", ConsumptionRecord, ctx.a.record, ctx.b.record},
            {"accounting gap", AccountingGap, ctx.a.gap, ctx.b.gap}
          ] do
        # ⚠️ NotFound, not Forbidden -- MEASURED. Forbidden would confirm to the
        # caller that the id names a real row, which is itself a cross-tenant
        # signal even when the body is withheld.
        assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} =
                 Ash.get(resource, theirs.id, tenant_opts(ctx.tenant_a, :normal_actor)),
               "#{label}: tenant A fetched tenant B's row by id"

        assert {:ok, _} = Ash.get(resource, mine.id, tenant_opts(ctx.tenant_a, :normal_actor)),
               "#{label}: a tenant cannot fetch its own row by id"
      end
    end
  end

  describe "🔒 attack: read with no tenant context at all (metering/FR-001)" do
    @tag subject: "Lagrange.Metering/unscoped-non-admin-read-returns"
    test "an unscoped non-admin read returns nothing rather than everything", ctx do
      # MEASURED: {:ok, []}. The value of asserting it is forward-looking --
      # see the moduledoc. A policy amended to treat a missing context as
      # "internal, allow" turns this into a full dump of every tenant, and
      # every other isolation test in the suite stays green.
      unscoped = [actor: Generators.Accounts.normal_actor()]

      for {label, list_fun} <- [
            {"consumption", &Metering.list_consumption!/1},
            {"accounting gaps", &Metering.list_accounting_gaps!/1}
          ] do
        assert [] == list_fun.(unscoped),
               "#{label}: a read with NO tenant context returned rows. Failing " <>
                 "open on a missing context exposes every tenant at once."
      end

      # Positive control: the same rows are reachable by the admin path, so the
      # emptiness above is the policy acting and not an empty table.
      admin_refs =
        Metering.list_consumption!(actor: ctx.admin) |> Enum.map(& &1.tenant_ref)

      assert ctx.tenant_a in admin_refs
      assert ctx.tenant_b in admin_refs
    end
  end

  describe "🔒 attack: write as a tenant (metering/FR-001)" do
    @tag subject: "Lagrange.Metering/tenant-record-accounting-gap"
    test "a tenant cannot record an accounting gap", ctx do
      # The gap in coverage T019 leaves. A tenant that could write
      # here could manufacture evidence that its own consumption was
      # unmeasurable -- `FR-029`'s gaps are what a disputed invoice falls back
      # on when a charge cannot be substantiated.
      assert {:error, %Ash.Error.Forbidden{}} =
               Metering.record_accounting_gap(
                 %{tenant_ref: ctx.tenant_a, reason: :write_failed},
                 tenant_opts(ctx.tenant_a, :normal_actor)
               )
    end

    @tag subject: "Lagrange.Metering/tenant-records-no-consumption"
    test "a tenant cannot record consumption, for itself or another tenant", ctx do
      for target <- [ctx.tenant_a, ctx.tenant_b] do
        assert {:error, %Ash.Error.Forbidden{}} =
                 Metering.record_consumption(
                   consumption_attrs(target),
                   tenant_opts(ctx.tenant_a, :normal_actor)
                 ),
               "tenant A recorded consumption for #{target}"
      end
    end

    @tag subject: "Lagrange.Metering/platform-admin-path-still-writes"
    test "the platform admin path still writes to both", ctx do
      # Without this, every refusal above would pass against a domain nobody
      # can write to at all -- including the metering handler itself.
      assert {:ok, _} =
               Metering.record_consumption(consumption_attrs(ctx.tenant_a), actor: ctx.admin)

      assert {:ok, _} =
               Metering.record_accounting_gap(
                 %{tenant_ref: ctx.tenant_a, reason: :backend_silent},
                 actor: ctx.admin
               )
    end
  end

  defp seed(tenant_ref, admin) do
    {:ok, record} = Metering.record_consumption(consumption_attrs(tenant_ref), actor: admin)

    {:ok, gap} =
      Metering.record_accounting_gap(%{tenant_ref: tenant_ref, reason: :write_failed},
        actor: admin
      )

    %{record: record, gap: gap}
  end

  defp consumption_attrs(tenant_ref) do
    %{
      tenant_ref: tenant_ref,
      source: "xt-#{System.unique_integer([:positive])}",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :backend_reported,
      unit: :input_tokens,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      quantity: Decimal.new(10)
    }
  end
end
