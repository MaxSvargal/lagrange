# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Metering.ConsumptionIsolationTest do
  @moduledoc """
  `metering/FR-001/S1` — a tenant reads the consumption recorded against it and
  no record recorded against another.

  The isolation predates this change; what is new is that a builder-facing
  surface is the first thing to depend on it. `ConsumptionRecord`'s moduledoc
  says a defect here exposes every other tenant's spend, which is why this is a
  frozen test rather than a note that a policy is present.

  ⚠️ The other tenant's records must be **absent**, not merely unlabelled. Each
  test here asserts what came back before asserting what did not.
  """
  # keep:real_schemas -- the sweep truncates every public table
  use Axonn.Platform.DataCase, async: false

  @moduletag :real_schemas

  alias Axonn.Scope
  alias Axonn.Studio
  alias Axonn.TestSupport.Generators

  setup do
    ours = Generators.Tenancy.active_tenant()
    theirs = Generators.Tenancy.active_tenant()

    {alice, _} = Generators.Accounts.user()
    Generators.Accounts.membership(alice, ours.id)
    {:ok, scope} = Scope.for_tenant(ours, actor: alice)

    record(ours.id, :input_tokens, 100)
    record(theirs.id, :input_tokens, 777)

    %{ours: ours, theirs: theirs, scope: scope}
  end

  @tag scenario: "metering/FR-001/S1"
  test "only our own records are returned", ctx do
    assert {:ok, records} = Axonn.Metering.list_consumption(tenant_options(ctx.ours.id))

    assert Enum.map(records, & &1.tenant_ref) == [ctx.ours.id]
    assert [%{quantity: quantity}] = records
    assert Decimal.to_integer(quantity) == 100
  end

  @tag scenario: "metering/FR-001/S1"
  test "the other tenant's records are absent, not unlabelled", ctx do
    {:ok, records} = Axonn.Metering.list_consumption(tenant_options(ctx.ours.id))

    refute Enum.any?(records, &(&1.tenant_ref == ctx.theirs.id))
    refute Enum.any?(records, &(Decimal.to_integer(&1.quantity) == 777))
  end

  @tag scenario: "metering/FR-001/S1"
  test "the surface a builder reaches carries the same isolation", ctx do
    assert {:ok, %{totals: [total]}} = Studio.organization_consumption(ctx.scope)
    assert Decimal.to_integer(total.quantity) == 100
  end

  test "the other tenant, asking the same question, gets its own answer", ctx do
    {:ok, records} = Axonn.Metering.list_consumption(tenant_options(ctx.theirs.id))

    assert Enum.map(records, & &1.tenant_ref) == [ctx.theirs.id]
  end

  defp tenant_options(tenant_id), do: [tenant: tenant_id, context: %{tenant_id: tenant_id}]

  defp record(tenant_ref, unit, quantity) do
    {:ok, record} =
      Axonn.Metering.record_consumption(
        %{
          source: "contract",
          source_event_id: "evt-#{System.unique_integer([:positive])}",
          key_origin: :platform_synthesized,
          tenant_ref: tenant_ref,
          unit: unit,
          quantity: Decimal.new(quantity),
          backend_kind: :direct_api,
          funding_source: :tenant_supplied,
          measurement: :platform_observed,
          occurred_at: DateTime.utc_now()
        },
        actor: Generators.Accounts.platform_admin()
      )

    record
  end
end
