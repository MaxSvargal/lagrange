defmodule Lagrange.Billing.PeriodStandingReadsTest do
  @moduledoc "`Lagrange.Billing.PeriodStanding.of/2` reads the tenant once from an id and not at all from a loaded tenant."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Billing.PeriodStanding
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Billing.PeriodStanding.of/2/loaded-tenant-is-not-read-again"
  test "an id costs one tenant read and a loaded tenant none, with the same standing" do
    tenant = Generators.Tenancy.active_tenant()

    {from_id, id_reads} = tenant_reads(fn -> PeriodStanding.of(tenant.id) end)
    {from_tenant, tenant_reads} = tenant_reads(fn -> PeriodStanding.of(tenant) end)

    assert id_reads == 1
    assert tenant_reads == 0
    assert from_tenant == from_id
  end

  defp tenant_reads(fun) do
    test = self()
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    id = "standing-reads-#{inspect(test)}"

    :telemetry.attach(
      id,
      [:lagrange, :platform, :test_repo, :query],
      fn _event, _measure, meta, _config ->
        if self() == test and String.contains?(to_string(meta[:query]), ~s(FROM "tenants" AS)),
          do: Agent.update(counter, &(&1 + 1))
      end,
      nil
    )

    try do
      {fun.(), Agent.get(counter, & &1)}
    after
      :telemetry.detach(id)
    end
  end
end
