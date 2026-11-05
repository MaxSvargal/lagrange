defmodule Lagrange.Engine.Flow.TenantSettingsTest do
  @moduledoc "`engine/FR-552`: a tenant's settings for a flow, a row checked against the flow's schema."
  # protects: engine/FR-552/S1 - a company's write is its own version 1, and
  # another company still resolves the code defaults.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Flow.Settings
  alias Lagrange.Engine.Test.SettingsFlows.Approval
  alias Lagrange.Examples.Given

  @moduletag given: [:tenant]

  defp write(values, scope),
    do: Lagrange.Engine.write_flow_settings(:settings_approval, values, scope: scope)

  @tag scenario: "engine/FR-552/S1"
  test "a company sets a two-level approval over a threshold", %{tenant: tenant} do
    {_manager, company_a} = Given.actor(:member, tenant)
    {_other, company_b} = Given.actor(:other_tenant, tenant)
    {_first, company_c} = Given.actor(:other_tenant, tenant)

    assert {:ok, _row} = write(%{route: :single}, company_c)
    assert {:ok, row} = write(%{threshold: 50_000, route: :two_level}, company_a)

    assert row.version == 1
    assert row.tenant_id == tenant.id
    assert row.values == %{"threshold" => "50000", "route" => "two_level"}

    assert {%{threshold: threshold, route: :two_level}, 1} = Settings.resolve(Approval, tenant.id)
    assert Decimal.equal?(threshold, 50_000)

    assert {%{threshold: default, route: :single}, nil} =
             Settings.resolve(Approval, company_b.tenant.id)

    assert Decimal.equal?(default, 0)
  end

  @tag scenario: "engine/FR-552/S1"
  test "only the flow's policy writes the row", %{tenant: tenant} do
    {_nobody, anonymous} = Given.actor(:anonymous, tenant)

    assert {:error, %Ash.Error.Forbidden{}} = write(%{route: :two_level}, anonymous)
  end
end
