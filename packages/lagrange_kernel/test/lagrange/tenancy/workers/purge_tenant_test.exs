defmodule Lagrange.Tenancy.Workers.PurgeTenantTest do
  @moduledoc """
  `Lagrange.Tenancy.Workers.PurgeTenant` never purges an organization that has a
  row, and refuses an argument that is not an id (`tenancy/FR-015`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy.Workers.PurgeTenant

  @tag subject: "Lagrange.Tenancy.Workers.PurgeTenant/tenant-restored-between-passes-not"
  test "a tenant restored between passes is not purged by the second" do
    restored = Generators.Tenancy.active_tenant()

    assert {:cancel, :tenant_still_exists} =
             perform_job(PurgeTenant, %{"tenant_id" => restored.id, "pass" => 2})

    assert {:ok, %{id: id}} = Ash.get(Lagrange.Tenancy.Tenant, restored.id, authorize?: false)
    assert id == restored.id
    refute_enqueued(worker: PurgeTenant)
  end

  @tag subject: "Lagrange.Tenancy.Workers.PurgeTenant/refuses-argument-not-id"
  test "refuses an argument that is not an id" do
    assert {:error, :not_a_tenant_id} = PurgeTenant.enqueue("../x")
  end
end
