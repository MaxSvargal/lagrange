defmodule Lagrange.Engine.Flow.TenantSettingsTest do
  @moduledoc "`engine/FR-552`: a tenant's settings for a flow, a row checked against the flow's schema."
  # protects: engine/FR-552/S1 - a company's write is its own version 1, and
  # another company still resolves the code defaults.
  # protects: engine/FR-552/S2 - an unknown key is refused by name, and the
  # stored row is unchanged.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Flow.Settings
  alias Lagrange.Engine.Test.SettingsFlows.Approval
  alias Lagrange.Examples.Given

  @moduletag given: [:tenant]

  defp write(values, scope),
    do: Lagrange.Engine.write_flow_settings(:settings_approval, values, scope: scope)

  defp history(scope),
    do: Lagrange.Engine.flow_settings_history!(:settings_approval, scope: scope)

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
  @tag subject: "Lagrange.Engine.Flow.Settings#write-only-through-flow-policy"
  test "only the flow's policy writes the row", %{tenant: tenant} do
    {_nobody, anonymous} = Given.actor(:anonymous, tenant)

    assert {:error, %Ash.Error.Forbidden{}} = write(%{route: :two_level}, anonymous)
  end

  @tag scenario: "engine/FR-552/S2"
  test "an unknown key is refused by name", %{tenant: tenant} do
    {_manager, scope} = Given.actor(:member, tenant)
    assert {:ok, _row} = write(%{threshold: 100, route: :single}, scope)

    assert {:error, %Ash.Error.Invalid{} = error} = write(%{"treshold" => 50_000}, scope)
    assert Exception.message(error) =~ "treshold"

    assert [%{version: 1, values: %{"threshold" => "100", "route" => "single"}}] = history(scope)
  end

  @tag scenario: "engine/FR-552/S2"
  @tag subject: "Lagrange.Engine.Flow.Settings#write-refused-per-key"
  test "a wrong type and a value outside a choice are refused per key", %{tenant: tenant} do
    {_manager, scope} = Given.actor(:member, tenant)

    assert {:error, %Ash.Error.Invalid{errors: errors}} =
             write(%{threshold: "many", route: :three_level}, scope)

    assert errors |> Enum.map(& &1.path) |> Enum.sort() == [["route"], ["threshold"]]
    assert history(scope) == []
  end
end
