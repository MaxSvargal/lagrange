defmodule Lagrange.ModelAccess.Images.TenantReadsTest do
  @moduledoc "`Images.choices/1` and `settings/1` read the tenant once from an id and not at all from a loaded tenant."
  use Lagrange.Engine.Test.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.ModelAccess.Images
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.ModelAccess.Images.settings/1/loaded-tenant-is-not-read-again"
  test "settings and choices: an id costs one tenant read, a loaded tenant none" do
    tenant = Generators.Tenancy.active_tenant()

    for call <- [&Images.settings/1, &Images.choices/1] do
      {from_id, id_reads} = tenant_reads(fn -> call.(tenant.id) end)
      {from_tenant, tenant_reads} = tenant_reads(fn -> call.(tenant) end)

      assert id_reads == 1
      assert tenant_reads == 0
      assert from_tenant == from_id
      assert capture_log(fn -> call.(tenant) end) == ""
    end
  end

  defp tenant_reads(fun) do
    test = self()
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    id = "images-reads-#{inspect(test)}"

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
