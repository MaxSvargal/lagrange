defmodule Lagrange.Metering.PlatformTokensByTenantTest do
  @moduledoc """
  `Lagrange.Metering.platform_tokens_by_tenant/1` sums each tenant over its own
  period in one grouped statement whose size does not grow with the tenants asked for
  (`admin-console/FR-006`).
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Queries

  alias Lagrange.Metering
  alias Lagrange.Platform.TestSupport.Generators

  defp record(tenant, at, overrides) do
    attrs =
      Map.merge(
        %{
          source: "test",
          source_event_id: "evt-#{System.unique_integer([:positive])}",
          key_origin: :backend_reported,
          tenant_ref: tenant,
          unit: :input_tokens,
          backend_kind: :delegated_cli,
          funding_source: :platform_supplied,
          measurement: :self_reported,
          quantity: Decimal.new(100),
          occurred_at: at
        },
        overrides
      )

    {:ok, _} = Metering.record_consumption(attrs, actor: Generators.Accounts.platform_admin())
  end

  defp tenant, do: "tenant-#{System.unique_integer([:positive])}"

  @tag subject: "Lagrange.Metering/each-tenant-sums-its-own-period-s"
  test "each tenant sums its own period's platform tokens and tool credits" do
    now = DateTime.utc_now()
    [a, b, idle] = [tenant(), tenant(), tenant()]

    record(a, DateTime.add(now, -10, :day), %{})
    record(a, DateTime.add(now, -40, :day), %{})
    record(a, now, %{funding_source: :tenant_supplied})

    record(a, now, %{
      unit: :requests,
      backend_kind: :platform_tool,
      measurement: :platform_observed,
      quantity: Decimal.new(1),
      credits: Decimal.new("0.5")
    })

    record(b, DateTime.add(now, -40, :day), %{quantity: Decimal.new(7)})
    record(b, DateTime.add(now, -1, :day), %{})

    periods = %{
      a => {DateTime.add(now, -30, :day), DateTime.add(now, 1, :day)},
      b => {DateTime.add(now, -60, :day), DateTime.add(now, -30, :day)},
      idle => {DateTime.add(now, -30, :day), DateTime.add(now, 1, :day)}
    }

    credit_tokens = Metering.Actions.PeriodTotals.credit_tokens(Decimal.new("0.5"))

    assert Metering.platform_tokens_by_tenant(periods) == %{
             a => 100 + credit_tokens,
             b => 7,
             idle => 0
           }
  end

  @tag subject: "Lagrange.Metering/250-tenants-are-one-statement"
  test "250 tenants are one statement the size of one tenant's" do
    now = DateTime.utc_now()
    period = {DateTime.add(now, -30, :day), now}

    [one] = capture_queries(fn -> Metering.platform_tokens_by_tenant(%{tenant() => period}) end)

    [many] =
      capture_queries(fn ->
        Metering.platform_tokens_by_tenant(Map.new(1..250, fn _ -> {tenant(), period} end))
      end)

    assert byte_size(many) == byte_size(one)
    assert byte_size(many) < 2_000
  end
end
